"""One persistent instance of the existing Apex API, behind a local HTTPS proxy.

Does not provision resources, read the bot DB, run Telegram or seed demo accounts.
"""
import argparse
import hashlib
import json
from contextlib import closing
from datetime import datetime, timezone
import os
from pathlib import Path
import re
import secrets
import sqlite3
import tempfile
from urllib.parse import urlsplit
from uuid import UUID

MAGIC = b"Apex360-center-v1\x00"
ROOT = Path(__file__).resolve().parents[1]


def settings():
    if (os.getenv("BOT_TOKEN") or os.getenv("DATABASE_PATH") or
            any(name.startswith("APEX_STAGING_") for name in os.environ)
            or os.getenv("RAILWAY_ENVIRONMENT_NAME") in ("staging", "production")):
        raise RuntimeError("Run separately from the bot, staging and original production.")
    folder = Path(os.environ["APEX_CENTER_DATA"])
    if (not folder.is_absolute() or folder.resolve() != folder or not folder.is_dir()
            or folder.is_relative_to(ROOT) or folder.stat().st_mode & 0o077):
        raise RuntimeError("Use a private, existing absolute data directory outside the checkout.")
    if os.getenv("RAILWAY_ENVIRONMENT_ID"):
        mount = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
        if not mount or not folder.is_relative_to(Path(mount).resolve()):
            raise RuntimeError("A persistent volume is required.")
    return folder / "center.sqlite3", str(UUID(os.environ["APEX_CENTER_ID"]))


def check_db(path, identity):
    if path.is_symlink() or not path.is_file() or path.stat().st_mode & 0o077:
        raise RuntimeError("Center storage unavailable or not private. No automatic initialization.")
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as conn:
        if conn.execute("SELECT id FROM apex_center_identity").fetchall() != [(identity,)]:
            raise RuntimeError("Wrong center identity.")
        if conn.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
            raise RuntimeError("Database integrity check failed.")


def database(path, identity, *, initialize=False):
    if initialize:
        if any(path.parent.iterdir()):
            raise RuntimeError("Initialization requires an empty directory.")
    else:
        check_db(path, identity)
    os.environ["DATABASE_PATH"] = str(path)
    from app import db, migrations
    if db.DB != path:
        raise RuntimeError("The database was imported before center isolation.")
    if not initialize:
        with closing(db.conn()) as conn:
            version = conn.execute("SELECT max(version) FROM schema_migrations").fetchone()[0]
        if version > migrations.TARGET_VERSION:
            raise RuntimeError("Refusing to downgrade the database.")
        if version == migrations.TARGET_VERSION:
            return
        migrations.backup_before_migration()
    else:
        path.touch(mode=0o600, exist_ok=False)
    db.init_db()
    migrations.migrate()
    if initialize:
        with closing(db.conn()) as conn, conn:
            conn.execute("CREATE TABLE apex_center_identity(id TEXT PRIMARY KEY)")
            conn.execute("INSERT INTO apex_center_identity VALUES(?)", (identity,))
    check_db(path, identity)


def snapshot(path, identity, archive, *, restore=False):
    """SQLite online snapshot. Authenticate the whole backup before publishing a restore."""
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    from cryptography.exceptions import InvalidTag
    key = bytes.fromhex(os.environ["APEX_BACKUP_KEY"])
    if len(key) != 32:
        raise ValueError("A separate 256-bit backup key is required.")
    archive = archive.absolute()
    if archive.resolve().is_relative_to(ROOT) or archive.is_symlink():
        raise ValueError("Keep the backup outside the checkout.")
    if restore and any(path.parent.iterdir()):
        raise RuntimeError("Restore requires an empty directory.")
    if not restore:
        check_db(path, identity)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        copy = Path(tmp) / "snapshot.sqlite3"
        if restore:
            with archive.open("rb") as source, copy.open("xb") as target:
                if source.read(len(MAGIC)) != MAGIC:
                    raise ValueError("Unknown backup format.")
                nonce = source.read(12)
                size = os.fstat(source.fileno()).st_size - source.tell() - 16
                if size <= 0:
                    raise ValueError("Incomplete backup.")
                source.seek(-16, 2)
                decrypt = Cipher(algorithms.AES(key), modes.GCM(nonce, source.read(16))).decryptor()
                decrypt.authenticate_additional_data(MAGIC + identity.encode())
                source.seek(len(MAGIC) + 12)
                while size:
                    chunk = source.read(min(size, 1024 * 1024))
                    if not chunk:
                        raise ValueError("Incomplete backup.")
                    target.write(decrypt.update(chunk))
                    size -= len(chunk)
                try:
                    target.write(decrypt.finalize())
                except InvalidTag:
                    raise ValueError("Backup authentication failed.") from None
            check_db(copy, identity)
            with closing(sqlite3.connect(copy)) as conn, conn:
                # A restore must not bring a previously revoked session back to life.
                if conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='family_report_access'").fetchone():
                    conn.execute("DELETE FROM family_report_access")
                conn.execute("UPDATE mobile_sessions SET revoked_at=? WHERE revoked_at IS NULL",
                             (datetime.now(timezone.utc).isoformat(),))
            os.link(copy, path)
        else:
            with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as source, \
                    closing(sqlite3.connect(copy)) as out:
                source.backup(out)
            check_db(copy, identity)
            nonce = secrets.token_bytes(12)
            encrypt = Cipher(algorithms.AES(key), modes.GCM(nonce)).encryptor()
            encrypt.authenticate_additional_data(MAGIC + identity.encode())
            with tempfile.TemporaryDirectory(dir=archive.parent) as dest:
                pending = Path(dest) / "archive"
                with copy.open("rb") as source, pending.open("xb") as target:
                    target.write(MAGIC + nonce)
                    for chunk in iter(lambda: source.read(1024 * 1024), b""):
                        target.write(encrypt.update(chunk))
                    target.write(encrypt.finalize() + encrypt.tag)
                    target.flush()
                    os.fsync(target.fileno())
                os.link(pending, archive)


def center_card(origin, identity, certificate=None):
    """Public enrollment metadata. Never include a password, token or private key."""
    data = {"version": 1, "origin": origin, "center": str(UUID(identity))}
    if certificate:
        import ssl
        if not re.fullmatch(r"-----BEGIN CERTIFICATE-----[A-Za-z0-9+/=\r\n]+-----END CERTIFICATE-----", certificate.strip()):
            raise ValueError("Provide one public TLS certificate")
        ssl.PEM_cert_to_DER_cert(certificate)
        data["certificate"] = certificate.strip()
    raw = json.dumps(data, sort_keys=True, separators=(",", ":")).encode("ascii")
    return raw, hashlib.sha256(raw).hexdigest()[:16].upper()


def secure_app(path, identity):
    from starlette.middleware.trustedhost import TrustedHostMiddleware
    from starlette.responses import Response
    from starlette.middleware.sessions import SessionMiddleware

    origin = os.environ["APEX_CENTER_ORIGIN"]
    host = urlsplit(origin).hostname
    if (not host or origin != "https://" + host or "." not in host
            or not re.fullmatch(r"[a-z0-9.-]+", host) or host.endswith(".up.railway.app")
            and "staging" in host):
        raise ValueError("Use the center's canonical HTTPS origin, without a path or port.")
    password, secret = os.environ["ADMIN_PASSWORD"], os.environ["ADMIN_SECRET"]
    if (not os.environ["ADMIN_USERNAME"].strip() or len(password.strip()) < 24
            or len(secret.strip()) < 32 or password == secret or "APEX_BACKUP_KEY" in os.environ):
        raise RuntimeError("Separate admin, session and offline backup secrets are required.")
    database(path, identity)
    from app import db
    from app.admin import app
    from starlette.concurrency import run_in_threadpool
    from starlette.responses import JSONResponse

    from app.family_portal import router as family_router
    app.include_router(family_router)
    db.CENTER_ID = identity
    app.state.student_code_only = True
    app.state.center_id = identity
    public_cert = os.getenv("APEX_CENTER_PUBLIC_CERT")
    raw, fingerprint = center_card(origin, identity,
                                   Path(public_cert).read_text("ascii") if public_cert else None)
    from fastapi import Request
    from app.admin import guard, page, pilot_overview

    @app.post("/admin/logout")
    def admin_logout(request: Request):
        from starlette.responses import RedirectResponse
        if request.session.get("admin"):
            request.session.clear()
        return RedirectResponse("/admin/login", 303)

    @app.get("/admin/pilot")
    def pilot(request: Request, download: bool = False):
        if (redirect := guard(request)):
            return redirect
        if download:
            return Response(raw, media_type="application/json", headers={
                "Content-Disposition": 'attachment; filename="apex-center.json"'})
        groups = " ".join(fingerprint[i:i+4] for i in range(0, 16, 4))
        return page("اتصال پایلوت", pilot_overview() + f"""<div class="card"><h2>اتصال گوشی به مرکز</h2>
            <p><bdi>{origin}</bdi></p>
            <p>۱. <a href="/admin/pilot?download=true">فایل اتصال مرکز</a> را روی گوشی دانش‌آموز باز کنید.
            در اپ «اتصال به مرکز» را بزنید و این فایل را انتخاب کنید.</p>
            <p>۲. کد تطبیق را فقط حضوری از همین صفحه وارد کنید. کد را همراه فایل نفرستید.</p>
            <p class="n"><bdi>{groups}</bdi></p>
            <p>۳. پس از تأیید نام میزبان، ورود را با حساب اختصاصی دانش‌آموز انجام دهید.</p>
            <a href="/admin/student-accounts">صدور حساب دانش‌آموز</a></div>""")

    def unavailable():
        return JSONResponse({"detail": "center_unavailable"}, status_code=503,
                            headers={"Retry-After": "30", "Cache-Control": "no-store"})

    @app.exception_handler(db.CenterUnavailable)
    async def storage_unavailable(request, exc):
        return unavailable()

    def check_store():
        with closing(db.conn()) as c:
            c.execute("SELECT 1 FROM mobile_study_activities LIMIT 1").fetchone()

    for middleware in app.user_middleware:
        if middleware.cls is SessionMiddleware:
            middleware.kwargs.update(max_age=3600, same_site="strict", https_only=True,
                                     session_cookie="__Host-apex_center", path="/")

    @app.middleware("http")
    async def center_security(request, call_next):
        if request.url.scheme != "https" or request.headers.get("host") != host:
            return Response(status_code=400)
        if request.headers.get("x-apex-center", identity) != identity:
            return Response(status_code=409, headers={"Cache-Control": "no-store"})
        if request.url.path in ("/docs", "/openapi.json", "/redoc", "/docs/oauth2-redirect"):
            return Response(status_code=404)
        if request.method not in ("GET", "HEAD"):
            if (request.headers.get("origin", origin) != origin or
                    (request.url.path.startswith(("/admin", "/counselor", "/family"))
                     and request.headers.get("origin") != origin)):
                return Response(status_code=403)
        if request.url.path.rstrip("/") in ("/api/v1/mobile/health", "/api/v1/mobile/capabilities"):
            try:
                await run_in_threadpool(check_store)
            except (db.CenterUnavailable, sqlite3.Error):
                return unavailable()
        response = await call_next(request)
        response.headers.update({
            "Strict-Transport-Security": "max-age=31536000",
            "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY",
            "Referrer-Policy": "same-origin", "Cache-Control": "no-store",
            "Content-Security-Policy": "frame-ancestors 'none'; base-uri 'none'; form-action 'self'; object-src 'none'",
        })
        return response

    app.add_middleware(TrustedHostMiddleware, allowed_hosts=[host], www_redirect=False)
    return app


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["init", "serve", "backup", "restore"])
    parser.add_argument("--archive", type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    path, identity = settings()
    if args.command == "init":
        database(path, identity, initialize=True)
    elif args.command == "serve":
        import uvicorn
        uvicorn.run(secure_app(path, identity), host="127.0.0.1", port=int(os.getenv("PORT", "8080")),
                    proxy_headers=True, forwarded_allow_ips="127.0.0.1", access_log=False,
                    server_header=False, workers=1)
    else:
        if not args.archive:
            parser.error("--archive is required")
        archive = args.archive
        if args.command == "backup" and archive.is_dir():
            archive = archive / datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S.apex")
        snapshot(path, identity, archive, restore=args.command == "restore")


if __name__ == "__main__":
    main()
