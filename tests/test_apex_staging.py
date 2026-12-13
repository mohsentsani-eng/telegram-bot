from contextlib import closing
from types import SimpleNamespace
import sqlite3

import pytest
from aiogram import Bot, Dispatcher
from aiogram.types import Update

from tools import apex_staging


def test_settings_reject_production_and_inherited_config(monkeypatch):
    monkeypatch.setenv("RAILWAY_ENVIRONMENT_NAME", "production")
    with pytest.raises(RuntimeError, match="named staging"):
        apex_staging.settings()
    monkeypatch.setenv("RAILWAY_ENVIRONMENT_NAME", "staging")
    monkeypatch.setenv("DATABASE_PATH", "/data/taranom.db")
    with pytest.raises(RuntimeError, match="Remove inherited"):
        apex_staging.settings()
    monkeypatch.delenv("DATABASE_PATH")
    monkeypatch.setenv("BOT_TOKEN", "inherited")
    with pytest.raises(RuntimeError, match="Remove inherited"):
        apex_staging.settings()
    monkeypatch.delenv("BOT_TOKEN")
    with pytest.raises(RuntimeError, match="ephemeral staging"):
        apex_staging.settings()
    monkeypatch.setenv("APEX_STAGING_EPHEMERAL", "1")
    monkeypatch.setenv("RAILWAY_VOLUME_MOUNT_PATH", "/data")
    with pytest.raises(RuntimeError, match="no volume"):
        apex_staging.settings()
    monkeypatch.delenv("RAILWAY_VOLUME_MOUNT_PATH")
    monkeypatch.setenv("APEX_TELEGRAM_BOT_USERNAME", "TaranomHamDeliBot")
    with pytest.raises(RuntimeError, match="dedicated staging bot"):
        apex_staging.settings()


def test_db_marker_rejects_existing_unrelated_db(tmp_path):
    db = tmp_path / "test.sqlite3"
    with closing(sqlite3.connect(db)) as conn, conn:
        conn.execute("CREATE TABLE old_table (value INTEGER)")
    with pytest.raises(RuntimeError, match="does not belong"):
        apex_staging.initialize_db(db, 123)
    with closing(sqlite3.connect(db)) as conn:
        assert conn.execute("SELECT name FROM sqlite_master").fetchall() == [("old_table",)]
    staging = tmp_path / "staging.sqlite3"
    apex_staging.initialize_db(staging, 123)
    apex_staging.initialize_db(staging, 123)
    with pytest.raises(RuntimeError, match="different test account"):
        apex_staging.initialize_db(staging, 456)


def test_wrong_bot_identity_fails_before_polling():
    with pytest.raises(RuntimeError, match="configured staging bot"):
        apex_staging.verify_bot_identity(
            SimpleNamespace(is_bot=True, username="TaranomHamDeliBot"), "ApexStagingBot"
        )
    apex_staging.verify_bot_identity(
        SimpleNamespace(is_bot=True, username="ApexStagingBot"), "ApexStagingBot"
    )


def test_telegram_router_restricts_confirmation_to_the_test_account(monkeypatch):
    import asyncio

    calls, answers = [], []
    challenge_id, secret = "a" * 12, "b" * 32

    async def answer(bot, method, **kwargs):
        answers.append(method)
        return True

    def approve(*args):
        calls.append(args)
        return True

    async def exercise():
        async with Bot("123456:dummy-token") as bot:
            monkeypatch.setattr(Bot, "__call__", answer)
            dispatcher = Dispatcher()
            dispatcher.include_router(apex_staging.telegram_router(123, approve))

            def user(user_id):
                return {"id": user_id, "is_bot": False, "first_name": "Synthetic"}

            await dispatcher.feed_update(bot, Update.model_validate({
                "update_id": 1, "message": {
                    "message_id": 1, "date": 0, "chat": {"id": 123, "type": "private"},
                    "from": user(123), "text": f"/start mobile_{challenge_id}_{secret}",
                    "entities": [{"type": "bot_command", "offset": 0, "length": 6}],
                },
            }))
            assert answers[0].reply_markup.inline_keyboard[0][0].callback_data == (
                f"m_auth:{challenge_id}:{secret}"
            )

            for actor in (456, 123):
                await dispatcher.feed_update(bot, Update.model_validate({
                    "update_id": actor, "callback_query": {
                        "id": str(actor), "from": user(actor), "chat_instance": "test",
                        "data": f"m_auth:{challenge_id}:{secret}",
                    },
                }))

    asyncio.run(exercise())
    assert calls == [(challenge_id, secret, 123)]


def test_seed_is_idempotent_on_its_own_database(tmp_path, monkeypatch):
    from app import db, migrations
    from app.counselor_portal import _hash_password

    path = tmp_path / "staging.sqlite3"
    apex_staging.initialize_db(path, 123)
    monkeypatch.setattr(db, "DB", path)
    db.init_db()
    migrations.migrate()
    for _ in range(2):
        apex_staging.seed_test_accounts(db, 123, "test-password-not-for-use", _hash_password)

    assert db.get_student_by_tg(123)["id"] == -21
    with closing(db.conn()) as conn:
        assert conn.execute("SELECT COUNT(*) FROM student_counselor_assignments WHERE student_id=-21 AND active=1").fetchone()[0] == 1
        assert conn.execute("SELECT COUNT(*) FROM counselor_accounts").fetchone()[0] == 1
        assert conn.execute("SELECT COUNT(*) FROM students").fetchone()[0] == 1


def test_short_staging_cutoff_must_be_absolute_and_within_30_minutes():
    from datetime import datetime, timezone
    now = datetime(2026, 11, 28, 12, tzinfo=timezone.utc)
    remaining = apex_staging.time_remaining("2026-11-28T16:00:00+03:30", now)
    assert remaining == 1800
    for invalid in ("2026-11-28T13:00:00", "2026-11-28T12:30:01Z", "2026-11-28T12:00Z"):
        with pytest.raises(ValueError):
            apex_staging.time_remaining(invalid, now)


def test_staging_watchdog_stops_a_blocked_startup():
    import subprocess
    import sys

    result = subprocess.run(
        [sys.executable, "-c", """
from datetime import datetime, timedelta, timezone
import os
from time import sleep
from tools import apex_staging

apex_staging.settings = lambda: ('SyntheticBot', 123)
os.environ['APEX_STAGING_STOP_AT'] = (
    datetime.now(timezone.utc) + timedelta(seconds=0.5)
).isoformat()

def block_startup(*args):
    print('synthetic startup blocked', flush=True)
    sleep(20)
    raise AssertionError('watchdog failed to stop staging')

apex_staging.serve = block_startup
apex_staging.main()
"""],
        capture_output=True,
        text=True,
        timeout=15,
    )
    assert result.returncode == 0, result.stderr
    assert "synthetic startup blocked" in result.stdout


def test_code_only_staging_without_telegram():
    """Import the DB and application in a fresh process, never the developer's environment."""
    import secrets
    import subprocess
    import sys
    from datetime import datetime, timedelta, timezone
    from pathlib import Path

    root = Path(__file__).resolve().parents[1]
    env = {
        "RAILWAY_ENVIRONMENT_NAME": "staging",
        "APEX_STAGING_EPHEMERAL": "1",
        "APEX_STAGING_CODE_ONLY": "1",
        "APEX_STAGING_STOP_AT": (datetime.now(timezone.utc) + timedelta(minutes=1)).isoformat(),
        "ADMIN_USERNAME": "synthetic",
        "ADMIN_PASSWORD": secrets.token_hex(24),
        "ADMIN_SECRET": secrets.token_hex(24),
        "APEX_STAGING_COUNSELOR_PASSWORD": secrets.token_hex(24),
    }
    subprocess.run([sys.executable, "-c", """
from unittest.mock import patch
import httpx
from tools import apex_staging

async def check(server):
    app = server.config.app
    async with app.router.lifespan_context(app):
        from app.student_credentials import issue
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app),
                                     base_url="https://test.invalid") as client:
            api = "/api/v1/mobile"
            assert (await client.get(api + "/health")).json()["ok"]
            caps = (await client.get(api + "/capabilities")).json()
            assert caps["authentication"] == "student-code" and caps["student_code_auth"]
            assert caps["personal_plan_sync"] and caps["telegram_bot_username"] is None
            for suffix in ("", "/fake"):
                assert (await client.post(api + "/auth/challenge" + suffix, json={"secret":"x"})).status_code == 503
            _, code, password = issue(-21)
            login = await client.post(api + "/auth/student-code", json={
                "code": code, "password": password, "new_password": "synthetic-pilot-only",
            })
            assert login.status_code == 200, login.status_code
            headers = {"Authorization": "Bearer " + login.json()["access_token"]}
            context = api + "/student/counselor"
            assert (await client.get(context)).status_code == 401
            assert (await client.get(context, headers=headers)).json()["assignment"]["id"]

with patch.object(apex_staging.uvicorn.Server, "serve", check), patch.object(
    apex_staging, "Bot", side_effect=AssertionError("unexpected Telegram connection")
):
    apex_staging.main()
"""], cwd=root, env=env, check=True, timeout=40)


def test_staging_refuses_preloaded_database(tmp_path, monkeypatch):
    from app import db

    other = tmp_path / "other.sqlite3"
    monkeypatch.setattr(db, "DB", other)
    target = tmp_path / "temp.sqlite3"
    monkeypatch.setenv("DATABASE_PATH", str(target))
    with pytest.raises(RuntimeError, match="before isolation"):
        apex_staging.serve(target, None, -21, "unused")
    assert not other.exists() and not target.exists()


def test_pilot_credentials_are_role_and_deadline_bound():
    import secrets

    cutoff = "2026-12-13T15:00:00+00:00"
    ticket = cutoff + "|" + secrets.token_hex(32)
    manager, advisor = apex_staging.pilot_passwords(ticket, cutoff)
    assert manager != advisor and len(manager) == len(advisor) == 64
    with pytest.raises(ValueError, match="stale"):
        apex_staging.pilot_passwords(ticket, "2026-12-13T15:05:00+00:00")
    with pytest.raises(ValueError, match="Invalid"):
        apex_staging.pilot_passwords(cutoff + "|short", cutoff)
