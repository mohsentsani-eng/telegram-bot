"""One disposable central API for the Android app and the two browser portals over USB."""
import argparse
from contextlib import ExitStack, closing
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile

PORT = 8765
ROOT = Path(__file__).resolve().parents[1]


def certificate(directory):
    cert = directory / "apex-conference.pem"
    key = directory / "server.key"
    subprocess.run(["openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                    "-days", "1", "-subj", "/CN=localhost", "-addext",
                    "subjectAltName=IP:127.0.0.1,DNS:localhost", "-keyout", str(key),
                    "-out", str(cert)], check=True, capture_output=True)
    return cert, key


def serve(directory):
    import uvicorn
    from starlette.middleware.trustedhost import TrustedHostMiddleware
    from app import admin, db
    from app.student_credentials import password_record
    from tools.mobile_test_api import ADMIN_USERNAME, COUNSELOR_USERNAME, STUDENT_ID, seed
    counselor_password = secrets.token_urlsafe(16)
    student_password = secrets.token_urlsafe(14)
    from app import advisor_messages
    counselor_id = seed(counselor_password)
    with closing(db.conn()) as conn:
        assignment = advisor_messages.assignment(conn, STUDENT_ID, counselor_id=counselor_id)
    status, _ = advisor_messages.save(
        STUDENT_ID, assignment["id"], secrets.token_hex(16), "counselor",
        "سلام! برنامهٔ این هفته را ببین و دربارهٔ اولین نوبت برایم بنویس.",
        counselor_id=counselor_id)
    if status != "saved":
        raise RuntimeError("Conference inbox initialization failed")
    with closing(db.conn()) as conn, conn:
        salt, digest = password_record(student_password)
        conn.execute("INSERT INTO student_credentials(student_id,code,salt,digest) VALUES(?,?,?,?)",
                     (STUDENT_ID, "APX-0000000000000044", salt, digest))
    if os.getenv("PILOT_FIXTURE_ID"):
        admin.app.state.center_id = os.environ["PILOT_FIXTURE_ID"]
        admin.app.state.student_code_only = True
    admin.app.add_middleware(TrustedHostMiddleware, allowed_hosts=["localhost", "127.0.0.1"])
    print(f"Admin: {ADMIN_USERNAME} / {os.environ['ADMIN_PASSWORD']}\n"
          f"Counselor: {COUNSELOR_USERNAME} / {counselor_password}\n"
          f"Student: APX-0000000000000044 / {student_password}", flush=True)
    uvicorn.run(admin.app, host="127.0.0.1", port=PORT, ssl_keyfile=str(directory / "server.key"),
                ssl_certfile=str(directory / "apex-conference.pem"), access_log=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--usb", action="store_true", help="pair a single authorized Android device with adb")
    parser.add_argument("--minutes", type=int, choices=range(1, 26), default=25, metavar="1..25")
    parser.add_argument("--pilot-card", action="store_true", help="pair a disposable test center with the pilot APK")
    args = parser.parse_args()
    if args.pilot_card and not args.usb:
        parser.error("--pilot-card is for the isolated USB rehearsal")
    with tempfile.TemporaryDirectory(prefix="apex44-") as tmp, ExitStack() as cleanup:
        directory = Path(tmp)
        cert, _ = certificate(directory)
        if args.usb:
            serial = subprocess.check_output(["adb", "get-serialno"], text=True).strip()
            adb = ["adb", "-s", serial]
            mapping = f"tcp:{PORT}"
            subprocess.run([*adb, "reverse", "--no-rebind", mapping, mapping], check=True)
            cleanup.callback(subprocess.run, [*adb, "reverse", "--remove", mapping], check=False)
            device_file = "/sdcard/Download/apex44-" + secrets.token_hex(4) + ".pem"
            payload = cert
            if args.pilot_card:
                from uuid import uuid4
                from tools.apex_center import center_card
                fixture_id = str(uuid4())
                card, confirmation = center_card(f"https://127.0.0.1:{PORT}", fixture_id, cert.read_text())
                payload = directory / "apex-center.json"
                payload.write_bytes(card)
                device_file = "/sdcard/Download/apex56-" + secrets.token_hex(4) + ".json"
                print("Fixture verification:", confirmation, flush=True)
            subprocess.run([*adb, "push", str(payload), device_file], check=True)
            cleanup.callback(subprocess.run, [*adb, "shell", "rm", "-f", device_file], check=False)
            print("Select this session certificate:", device_file, flush=True)
        print(f"Session certificate: {cert}\nhttps://127.0.0.1:{PORT}/admin/login\n"
              f"https://127.0.0.1:{PORT}/counselor/login", flush=True)
        env = dict(PATH=os.environ["PATH"], PYTHONIOENCODING="utf-8", DATABASE_PATH=str(directory / "session.sqlite"),
                   ADMIN_USERNAME="apex-test-admin", ADMIN_PASSWORD=secrets.token_urlsafe(16),
                   ADMIN_SECRET=secrets.token_urlsafe(40))
        if args.pilot_card:
            env["PILOT_FIXTURE_ID"] = fixture_id
        try:
            subprocess.run([sys.executable, "-c",
                            "from tools.mobile_conference import serve, Path; import sys; serve(Path(sys.argv[1]))",
                            tmp], cwd=ROOT, env=env, timeout=args.minutes * 60, check=True)
        except subprocess.TimeoutExpired:
            print(f"Conference session ended after {args.minutes} minutes.", flush=True)


if __name__ == "__main__":
    main()
