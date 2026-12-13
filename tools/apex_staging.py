"""Dedicated HTTPS pilot backend. Run only in an empty staging service."""
import asyncio
from contextlib import asynccontextmanager, closing, suppress
from datetime import datetime, timedelta, timezone
import os
import hmac
import secrets
from pathlib import Path
import re
import sqlite3
from tempfile import TemporaryDirectory
from threading import Timer

from aiogram import Bot, Dispatcher, F, Router
from aiogram.filters import CommandStart
from aiogram.types import InlineKeyboardButton, InlineKeyboardMarkup
import uvicorn


PRODUCTION_BOT = "taranomhamdelibot"
CHALLENGE = re.compile(r"mobile_([a-f0-9]{12})_([a-f0-9]{32})")
CALLBACK = re.compile(r"m_auth:([a-f0-9]{12}):([a-f0-9]{32})")


def settings():
    if os.getenv("RAILWAY_ENVIRONMENT_NAME") != "staging":
        raise RuntimeError("This entry point requires an environment named staging.")
    # Reject any inherited database, bot token, or production bot username.
    if os.getenv("DATABASE_PATH") or os.getenv("BOT_TOKEN"):
        raise RuntimeError("Remove inherited DATABASE_PATH and BOT_TOKEN from staging.")
    if os.getenv("RAILWAY_VOLUME_MOUNT_PATH"):
        raise RuntimeError("The short-lived staging service must have no volume.")
    if os.getenv("APEX_STAGING_EPHEMERAL") != "1":
        raise RuntimeError("Enable ephemeral staging explicitly.")
    mode = os.getenv("APEX_STAGING_CODE_ONLY", "0")
    if mode not in ("0", "1"):
        raise ValueError("APEX_STAGING_CODE_ONLY must be 0 or 1.")
    if mode == "1":
        # Negative IDs are reserved for students without a Telegram identity.
        expected_bot, tester_id = None, -21
    else:
        expected_bot = os.environ["APEX_TELEGRAM_BOT_USERNAME"]
        if expected_bot.lower() == PRODUCTION_BOT:
            raise RuntimeError("Use a dedicated staging bot.")
        tester_id = int(os.environ["APEX_STAGING_TELEGRAM_ID"])
        if tester_id <= 0:
            raise ValueError("Expected the numeric ID of a dedicated Telegram test account.")
    for name in ("ADMIN_PASSWORD", "ADMIN_SECRET", "APEX_STAGING_COUNSELOR_PASSWORD"):
        if len(os.environ[name]) < 24:
            raise ValueError(f"{name} must contain at least 24 characters.")
    if not os.environ["ADMIN_USERNAME"].strip():
        raise ValueError("ADMIN_USERNAME must be set.")
    return expected_bot, tester_id


def time_remaining(deadline, now=None):
    cutoff = datetime.fromisoformat(deadline)
    if cutoff.tzinfo is None:
        raise ValueError("Use a timezone-qualified staging cutoff.")
    remaining = cutoff - (now or datetime.now(timezone.utc))
    if not timedelta(0) < remaining <= timedelta(minutes=30):
        raise ValueError("The cutoff must be in the next 30 minutes.")
    return remaining.total_seconds()


def verify_bot_identity(actual, expected_bot):
    if (not actual.is_bot or not actual.username
            or actual.username.lower() == PRODUCTION_BOT
            or actual.username.lower() != expected_bot.lower()):
        raise RuntimeError("The token does not identify the configured staging bot.")


def initialize_db(path, tester_id):
    """Mark a new file before migrations and reject files from other services."""
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists():
        with closing(sqlite3.connect(path)) as conn, conn:
            conn.execute("CREATE TABLE apex_staging_identity (tester_id INTEGER NOT NULL)")
            conn.execute("INSERT INTO apex_staging_identity VALUES (?)", (tester_id,))
    with closing(sqlite3.connect(f"{path.as_uri()}?mode=ro", uri=True)) as conn:
        try:
            owners = conn.execute("SELECT tester_id FROM apex_staging_identity").fetchall()
        except sqlite3.OperationalError as error:
            raise RuntimeError("The database does not belong to Apex360 Staging.") from error
        if owners != [(tester_id,)]:
            raise RuntimeError("The staging database belongs to a different test account.")


def seed_test_accounts(db, tester_id, counselor_password, password_hash):
    with closing(db.conn()) as conn, conn:
        conn.execute(
            """INSERT INTO students(id, telegram_id, first_name, last_name, grade)
               VALUES(-21, ?, 'دانش‌آموز', 'ساختگی Staging', 'دهم')
               ON CONFLICT(id) DO NOTHING""",
            (tester_id,),
        )
        account = conn.execute(
            "SELECT counselor_id FROM counselor_accounts WHERE username=?",
            ("apex-staging-counselor",),
        ).fetchone()
        if account is None:
            counselor_id = conn.execute(
                "INSERT INTO counselors(name) VALUES('مشاور ساختگی Staging')"
            ).lastrowid
            conn.execute(
                "INSERT INTO counselor_accounts(counselor_id,username,password_hash) VALUES(?,?,?)",
                (counselor_id, "apex-staging-counselor", password_hash(counselor_password)),
            )
        else:
            counselor_id = account[0]
        # Populate the synthetic pair once, preserving later assignment history.
        conn.execute(
            """INSERT INTO student_counselor_assignments(student_id,counselor_id,active)
               SELECT -21, ?, 1 WHERE NOT EXISTS
               (SELECT 1 FROM student_counselor_assignments WHERE student_id=-21)""",
            (counselor_id,),
        )


def telegram_router(tester_id, approve):
    router = Router()

    @router.message(CommandStart(), F.chat.type == "private", F.from_user.id == tester_id)
    async def start(message, command):
        challenge = CHALLENGE.fullmatch(command.args or "")
        if not challenge:
            await message.answer("برای ورود آزمایشی، پیوند تأیید را از اپ Apex360 باز کنید.")
            return
        challenge_id, secret = challenge.groups()
        markup = InlineKeyboardMarkup(inline_keyboard=[[
            InlineKeyboardButton(
                text="تأیید ورود آزمایشی",
                callback_data=f"m_auth:{challenge_id}:{secret}",
            )
        ]])
        await message.answer("درخواست ورود به محیط آزمایشی Apex360", reply_markup=markup)

    @router.callback_query(F.from_user.id == tester_id, F.data.startswith("m_auth:"))
    async def confirm(callback):
        match = CALLBACK.fullmatch(callback.data or "")
        if match and await asyncio.to_thread(approve, *match.groups(), tester_id):
            await callback.answer("ورود آزمایشی تأیید شد.", show_alert=True)
        else:
            await callback.answer("درخواست معتبر نیست یا منقضی شده است.", show_alert=True)

    return router


def pilot_passwords(ticket, cutoff):
    """One-use configuration for the isolated code-only pilot, bound to its expiry."""
    expires, _, key = ticket.partition("|")
    if expires != cutoff or not re.fullmatch(r"[a-f0-9]{64}", key):
        raise ValueError("Invalid or stale staging run.")
    return tuple(hmac.digest(bytes.fromhex(key), f"{role}:{cutoff}".encode(), "sha256").hex()
                 for role in ("admin", "counselor"))


def main():
    expected_bot, tester_id = settings()
    cutoff = os.environ["APEX_STAGING_STOP_AT"]
    ticket = os.environ.pop("APEX_STAGING_RUN", None)
    if ticket is not None:
        if expected_bot is not None:
            raise RuntimeError("The automated pilot requires code-only staging.")
        manager, advisor = pilot_passwords(ticket, cutoff)
        # Process-local credentials only. Never change existing Railway credentials.
        os.environ.update(ADMIN_USERNAME="apex-pilot", ADMIN_PASSWORD=manager,
                          APEX_STAGING_COUNSELOR_PASSWORD=advisor,
                          ADMIN_SECRET=secrets.token_urlsafe(48))
    # Enforce the cutoff even if startup or graceful shutdown hangs.
    watchdog = Timer(time_remaining(cutoff), os._exit, args=(0,))
    watchdog.daemon = True
    watchdog.start()
    try:
        with TemporaryDirectory(prefix="apex360-staging-") as directory:
            serve(Path(directory) / "staging.sqlite3", expected_bot, tester_id, cutoff)
    finally:
        watchdog.cancel()


def serve(path, expected_bot, tester_id, cutoff):
    os.environ["DATABASE_PATH"] = str(path)
    from app import db
    # Site customization or a preload must never redirect staging writes.
    if db.DB.resolve() != path.resolve():
        raise RuntimeError("Staging database was bound before isolation.")
    from app import admin, migrations
    from app.counselor_portal import _hash_password
    from app.mobile_api import approve_mobile_challenge

    admin.app.state.student_code_only = expected_bot is None

    def initialize():
        initialize_db(path, tester_id)
        db.init_db()
        migrations.migrate()
        seed_test_accounts(
            db, tester_id, os.environ["APEX_STAGING_COUNSELOR_PASSWORD"], _hash_password
        )

    @asynccontextmanager
    async def lifespan(_app):
        if expected_bot is None:
            initialize()
            yield
            return
        async with Bot(os.environ["APEX_STAGING_BOT_TOKEN"]) as bot:
            verify_bot_identity(await bot.get_me(), expected_bot)
            initialize()
            dispatcher = Dispatcher()
            dispatcher.include_router(telegram_router(tester_id, approve_mobile_challenge))
            polling = asyncio.create_task(dispatcher.start_polling(
                bot, handle_signals=False, close_bot_session=False,
                allowed_updates=["message", "callback_query"],
            ))
            try:
                yield
            finally:
                polling.cancel()
                with suppress(asyncio.CancelledError):
                    await polling

    admin.app.router.lifespan_context = lifespan
    server = uvicorn.Server(uvicorn.Config(
        admin.app, host="0.0.0.0", port=int(os.environ.get("PORT", "8080")),
        access_log=False, timeout_graceful_shutdown=5,
    ))

    async def run():
        loop = asyncio.get_running_loop()
        stop = loop.call_later(max(0, time_remaining(cutoff) - 6), setattr, server, "should_exit", True)
        try:
            await server.serve()
        finally:
            stop.cancel()

    asyncio.run(run())


if __name__ == "__main__":
    main()
