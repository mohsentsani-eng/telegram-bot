"""Isolated mobile login smoke tests; never use the production database."""
import sqlite3

import pytest
from pathlib import Path

from app import db, mobile_api


def test_mobile_login_and_profile(tmp_path, monkeypatch):
    database = tmp_path / "mobile_auth_test.sqlite3"
    monkeypatch.setattr(db, "DB", database)
    c = db.conn()
    c.executescript("""
        CREATE TABLE students (
            id INTEGER PRIMARY KEY,
            telegram_id INTEGER UNIQUE NOT NULL,
            first_name TEXT NOT NULL,
            last_name TEXT NOT NULL,
            grade TEXT NOT NULL,
            track TEXT,
            city TEXT,
            registered INTEGER NOT NULL DEFAULT 1
        );
        CREATE TABLE mobile_auth_challenges (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            challenge_id TEXT NOT NULL UNIQUE,
            secret_hash TEXT NOT NULL,
            telegram_id INTEGER,
            status TEXT NOT NULL DEFAULT 'pending',
            expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL,
            approved_at TEXT,
            consumed_at TEXT
        );
        CREATE TABLE mobile_sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            telegram_id INTEGER NOT NULL,
            access_token_hash TEXT NOT NULL UNIQUE,
            refresh_token_hash TEXT NOT NULL UNIQUE,
            access_expires_at TEXT NOT NULL,
            refresh_expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL,
            revoked_at TEXT
        );
        INSERT INTO students (telegram_id,first_name,last_name,grade,track,city)
        VALUES (123456,'دانش','آموز','دهم','تجربی','سبزوار');
    """)
    c.commit()
    c.close()

    challenge = mobile_api.create_auth_challenge(mobile_api.ChallengeRequest())
    payload = challenge["verification_url"].split("start=", 1)[1].split("_")
    challenge_id, secret = payload[1], payload[2]
    poll = mobile_api.ChallengePollRequest(secret=secret)
    assert mobile_api.poll_auth_challenge(challenge_id, poll)["status"] == "pending"
    assert not mobile_api.approve_mobile_challenge(challenge_id, "wrong", 123456)
    assert mobile_api.approve_mobile_challenge(challenge_id, secret, 123456)
    login = mobile_api.poll_auth_challenge(challenge_id, poll)
    assert login["status"] == "authenticated"
    assert mobile_api.poll_auth_challenge(challenge_id, poll)["status"] == "consumed"

    bearer = "Bearer " + login["access_token"]
    profile = mobile_api.mobile_student_profile(authorization=bearer)
    assert profile["first_name"] == "دانش"
    assert profile["grade"] == "دهم"
    assert "phone" not in profile

    refreshed = mobile_api.refresh_session(
        mobile_api.RefreshRequest(refresh_token=login["refresh_token"])
    )
    assert refreshed["access_token"] != login["access_token"]
    try:
        mobile_api.refresh_session(
            mobile_api.RefreshRequest(refresh_token=login["refresh_token"])
        )
    except Exception as exc:
        assert getattr(exc, "status_code", None) == 401
    else:
        raise AssertionError("Reused refresh token must be rejected")

    # Sync one event twice: server must store it once and acknowledge both requests.
    from datetime import datetime, timezone
    db_conn = db.conn()
    db_conn.executescript("""
        CREATE TABLE mobile_study_activities (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL, event_id TEXT NOT NULL,
            subject TEXT NOT NULL, activity_type TEXT NOT NULL,
            duration_minutes INTEGER NOT NULL, test_count INTEGER NOT NULL,
            client_created_at TEXT NOT NULL, live_json TEXT NOT NULL DEFAULT '',
            received_at TEXT DEFAULT CURRENT_TIMESTAMP,
            UNIQUE(student_id,event_id)
        );
    """)
    db_conn.commit()
    db_conn.close()
    event = mobile_api.StudyActivityPayload(
        event_id="offline-event-0001", subject="زیست",
        activity_type="study", duration_minutes=45, test_count=10,
        created_at=datetime.now(timezone.utc),
    )
    request = mobile_api.StudySyncRequest(activities=[event])
    bearer_new = "Bearer " + refreshed["access_token"]
    first = mobile_api.sync_study_activities(request, authorization=bearer_new)
    second = mobile_api.sync_study_activities(request, authorization=bearer_new)
    assert first["accepted_event_ids"] == ["offline-event-0001"]
    assert second == first
    db_conn = db.conn()
    assert db_conn.execute("SELECT COUNT(*) FROM mobile_study_activities").fetchone()[0] == 1
    db_conn.close()

    # Logout revokes the refreshed session, not the previously rotated one.
    refreshed_bearer = "Bearer " + refreshed["access_token"]
    result = mobile_api.logout_session(
        mobile_api.LogoutRequest(refresh_token=refreshed["refresh_token"]),
        authorization=refreshed_bearer,
    )
    assert result == {"logged_out": True}
    for operation in (
        lambda: mobile_api.mobile_student_profile(authorization=refreshed_bearer),
        lambda: mobile_api.refresh_session(
            mobile_api.RefreshRequest(refresh_token=refreshed["refresh_token"])
        ),
    ):
        try:
            operation()
        except Exception as exc:
            assert getattr(exc, "status_code", None) == 401
        else:
            raise AssertionError("Logged-out session must not remain valid")


def test_approved_challenge_expires_without_issuing_tokens(tmp_path, monkeypatch):
    """An approved challenge must not be redeemable after its deadline."""
    from datetime import datetime, timedelta, timezone

    # Reuse the isolated schema and seeded student from the smoke test setup.
    database = tmp_path / "expiry.sqlite3"
    monkeypatch.setattr(db, "DB", database)
    c = db.conn()
    c.executescript("""
        CREATE TABLE students (
            id INTEGER PRIMARY KEY, telegram_id INTEGER UNIQUE NOT NULL,
            first_name TEXT NOT NULL, last_name TEXT NOT NULL,
            grade TEXT NOT NULL, track TEXT, city TEXT,
            registered INTEGER NOT NULL DEFAULT 1
        );
        CREATE TABLE mobile_auth_challenges (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            challenge_id TEXT NOT NULL UNIQUE, secret_hash TEXT NOT NULL,
            telegram_id INTEGER, status TEXT NOT NULL DEFAULT 'pending',
            expires_at TEXT NOT NULL, created_at TEXT NOT NULL,
            approved_at TEXT, consumed_at TEXT
        );
        CREATE TABLE mobile_sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            telegram_id INTEGER NOT NULL,
            access_token_hash TEXT NOT NULL UNIQUE,
            refresh_token_hash TEXT NOT NULL UNIQUE,
            access_expires_at TEXT NOT NULL, refresh_expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL, revoked_at TEXT
        );
        INSERT INTO students (telegram_id,first_name,last_name,grade)
        VALUES (123456,'دانش','آموز','دهم');
    """)
    c.commit()
    c.close()

    challenge = mobile_api.create_auth_challenge(mobile_api.ChallengeRequest())
    parts = challenge["verification_url"].split("start=", 1)[1].split("_")
    challenge_id, secret = parts[1], parts[2]
    assert mobile_api.approve_mobile_challenge(challenge_id, secret, 123456)
    c = db.conn()
    expired = (datetime.now(timezone.utc) - timedelta(seconds=5)).isoformat()
    c.execute("UPDATE mobile_auth_challenges SET expires_at=? WHERE challenge_id=?",
              (expired, challenge_id))
    c.commit()
    c.close()
    assert mobile_api.poll_auth_challenge(
        challenge_id, mobile_api.ChallengePollRequest(secret=secret)
    )["status"] == "expired"
    c = db.conn()
    assert c.execute("SELECT COUNT(*) FROM mobile_sessions").fetchone()[0] == 0
    c.close()


def test_local_api_login_plan_and_report_retry(tmp_path, monkeypatch):
    import re

    from fastapi.testclient import TestClient

    from tools.mobile_test_api import COUNSELOR_USERNAME, STUDENT_ID, create_app, seed

    monkeypatch.setattr(db, "DB", tmp_path / "apex-local.sqlite3")
    seed("counselor-test-only")
    c = db.conn()
    try:
        other = c.execute(
            "INSERT INTO students(telegram_id,first_name,last_name,grade) VALUES(4,'B','B','B')"
        ).lastrowid
        c.commit()
    finally:
        c.close()
    db.save_plan(other, "Other student's plan", {"schedule": []})
    client = TestClient(create_app("test-only"), base_url="http://127.0.0.1")
    route = "/api/v1/mobile/student/counselor"
    assert client.get(route).status_code == 401
    db.save_plan(STUDENT_ID, "برنامه شخصی", {"schedule": []})
    path = "/api/v1/mobile/auth/local"
    assert client.post(path, json={"code": "incorrect"}).status_code == 401
    login = client.post(path, json={"code": "test-only"}).json()
    headers = {"Authorization": "Bearer " + login["access_token"]}
    profile = client.get("/api/v1/mobile/student/profile", headers=headers)
    assert profile.json()["student_id"] == STUDENT_ID
    plan = client.get(route, headers=headers)
    assert plan.json()["assignment"]["name"] == "مشاور آزمایشی ترنم"
    assert plan.json()["plan"]["title"] == "برنامه آزمایشی مشاور"
    assert plan.headers["Cache-Control"] == "no-store"

    activity = {
        "event_id": "apex-offline-report-001", "subject": "ریاضی",
        "activity_type": "practice", "duration_minutes": 45,
        "test_count": 5, "created_at": "2026-11-27T12:00:00Z",
    }
    sync = "/api/v1/mobile/student/study-activities/sync"
    for _ in range(2):
        response = client.post(sync, json={"activities": [activity]}, headers=headers)
        assert response.json() == {"accepted_event_ids": [activity["event_id"]]}
    assert client.post("/counselor/login", data={
        "username": COUNSELOR_USERNAME, "password": "counselor-test-only",
    }, follow_redirects=False).status_code == 303
    page = client.get(f"/counselor/student/{STUDENT_ID}")
    assert "گزارش‌های Apex360" in page.text and "تمرین" in page.text
    assignment = plan.json()["assignment"]["id"]
    snapshot = "/api/v1/mobile/student/personal-plan"
    personal = {"ref":"p-33","subject":"زبان","day":"2026-12-12","start":475,
                "minutes":25,"tests":3,"written":2,"checked":False}
    payload = {"assignment_id":assignment,"cells":[personal],"revision":0}
    assert client.post(snapshot,json=payload).status_code==401
    assert client.post(snapshot,json={**payload,"assignment_id":assignment+1},headers=headers).status_code==403
    for invalid in [[personal,personal],[{**personal,"note":"private"}],[{**personal,"ref":"c-1-0"}]]:
        assert client.post(snapshot,json={**payload,"cells":invalid},headers=headers).status_code==422
    for _ in range(2):
        assert client.post(snapshot,json=payload,headers=headers).json()=={"revision":1}
    url=f"/counselor/student/{STUDENT_ID}/week-status?saturday=2026-12-12&assignment={assignment}"
    assert client.get(url).json()["personal"][0]["subject"]=="زبان"
    assert client.get(url.replace(f"/{STUDENT_ID}/",f"/{other}/")).status_code==403
    assert client.post(snapshot,json={**payload,"cells":[]},headers=headers).status_code==409
    updated={**personal,"day":"2026-12-13","subject":"عربی","checked":True}
    assert client.post(snapshot,json={**payload,"cells":[updated],"revision":1},headers=headers).json()=={"revision":2}
    cells=client.get(url).json()["personal"]
    assert len(cells)==1 and cells[0]["day"]=="2026-12-13" and cells[0]["checked"]
    assert client.post(snapshot,json={**payload,"revision":2,"cells":[]},headers=headers).json()=={"revision":3}
    assert not client.get(url).json()["personal"]
    csrf = re.search(r'name="csrf" value="([^"]+)"', page.text)[1]
    form = {"csrf": csrf, "title": "برنامه تازه", "schedule": "شنبه | 18:00 | 18:45 | علوم"}
    publish_url = f"/counselor/student/{STUDENT_ID}/plan"
    assert client.post(publish_url, data={**form, "csrf": "wrong"}).status_code == 403
    assert client.post(publish_url, data={**form, "schedule": "شنبه | 18:50 | 18:45 | علوم"}).status_code == 422
    assert client.post(f"/counselor/student/{other}/plan", data=form).status_code == 403
    collision = client.post(publish_url, data={
        **form, "schedule": "سه شنبه | ۱۸:۰۰ | ۱۸:۴۵ | علوم\nسه‌شنبه | 18:30 | 19:00 | ریاضی",
    })
    assert collision.status_code == 422 and collision.json()["detail"] == "overlapping_plan_blocks"
    assert client.post(publish_url, data={
        **form, "schedule": "شنبه | ۱۸:۰۰ | ۱۸:۴۵ | علوم",
    }, follow_redirects=False).status_code == 303
    assert client.get(route, headers=headers).json()["plan"]["schedule"] == [["شنبه", 1080, 1125, "علوم"]]

    for invalid in ("شنبه | 18:00 | 18:45 | علوم | فصل | ۱ | ۲ | توضیح | 100",
                    "شنبه | 18:00 | 18:45 | علوم | فصل | ۱ | ۲ | توضیح | 3\nشنبه | 19:00 | 19:30 | ریاضی | فصل | ۱ | ۲ | توضیح | ۳"):
        assert client.post(publish_url, data={**form, "schedule":invalid}).status_code==422
    for counts in ("-۱ | ۰", "۱ | ۱۰۰۱"):
        assert client.post(publish_url, data={**form, "schedule": form["schedule"]+" | فصل | "+counts}).status_code == 422
    assert client.post(publish_url, data={**form, "schedule": form["schedule"]+" | انرژی | ۵ | ۲ | مرور هفته | ۳"},
                       follow_redirects=False).status_code == 303
    with db.conn() as storage:
        ids = [r[0] for r in storage.execute("SELECT id FROM plans WHERE student_id=? ORDER BY id DESC", (STUDENT_ID,))]
        for i,day in enumerate(["2026-11-28","2026-11-21","2026-11-14","2026-11-07"]):
            storage.execute("UPDATE plans SET created_at=? WHERE id=?", (day+" 12:00:00",ids[i]))
    weekly = client.get(route, headers=headers).json()["plan"]
    assert weekly["from_week"]=="2026-11-28"
    assert weekly["history"][0]["id"]==ids[1] and weekly["history"][0]["from_week"]=="2026-11-21"
    assert "مرور هفته" not in client.get(f"/counselor/student/{STUDENT_ID}?live_week=2026-11-21").text
    assert weekly["schedule"][0][4:] == ["انرژی", 5, 2, "مرور هفته", 3]
    link = {"day":"2026-11-28","ref":f"c-{weekly['id']}-0","answered":2,
            "topic":"انرژی", "minutes":45, "tests":5, "written":2}
    result = {**activity,"subject":"علوم","event_id":"apex-live-plan-0002","live":link}
    for ref in ("c-999999-0", f"c-{weekly['id']}-1"):
        assert client.post(sync, json={"activities":[{**result,"live":{**link,"ref":ref}}]}, headers=headers).status_code == 409
    for _ in range(2):
        assert client.post(sync, json={"activities":[result]}, headers=headers).status_code == 200
    assert client.post(sync, json={"activities":[{**result,"live":{**link,"answered":3}}]}, headers=headers).status_code == 409
    week = client.get(f"/counselor/student/{STUDENT_ID}?live_week=2026-11-28").text
    assert "انرژی" in week and "2 از 2" in week and "انجام شد" in week
    assert "2 از 2" not in client.get(f"/counselor/student/{STUDENT_ID}?live_week=2026-12-05").text
    db.assign_counselor(STUDENT_ID, db.add_counselor("مشاور تازه"))
    reassigned = client.get(route, headers=headers).json()
    assert reassigned["assignment"]["name"] == "مشاور تازه"
    assert reassigned["plan"] is None
    assert client.post(publish_url, data=form).status_code == 403
    c = db.conn()
    try:
        assert c.execute("SELECT COUNT(*) FROM mobile_study_activities").fetchone()[0] == 2
        assert c.execute("SELECT COUNT(*) FROM plans").fetchone()[0] == 5
    finally:
        c.close()


def _serve_https(app, tmp_path, stack):
    import socket
    import ssl
    import subprocess
    import threading
    import time

    import httpx
    import uvicorn

    cert = tmp_path / "test-cert.pem"
    key = tmp_path / "test-key.pem"
    subprocess.run([
        "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
        "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:127.0.0.1",
        "-keyout", str(key), "-out", str(cert),
    ], check=True, capture_output=True)
    sock = stack.enter_context(socket.socket())
    sock.bind(("127.0.0.1", 0))
    origin = f"https://127.0.0.1:{sock.getsockname()[1]}"
    server = uvicorn.Server(uvicorn.Config(
        app, ssl_certfile=str(cert), ssl_keyfile=str(key), access_log=False,
    ))
    thread = threading.Thread(target=server.run, kwargs={"sockets": [sock]}, daemon=True)
    thread.start()

    def stop():
        server.should_exit = True
        thread.join(timeout=10)
        assert not thread.is_alive()

    stack.callback(stop)
    for _ in range(100):
        if server.started:
            break
        time.sleep(.05)
    else:
        raise RuntimeError("HTTPS fixture did not start")
    tls = ssl.create_default_context(cafile=str(cert))

    def client():
        return stack.enter_context(httpx.Client(base_url=origin, verify=tls, trust_env=False))

    return origin, str(cert), client


@pytest.fixture
def https_service(tmp_path):
    from contextlib import ExitStack
    from app import admin

    with ExitStack() as stack:
        yield _serve_https(admin.app, tmp_path, stack)


def test_v18_central_https_with_synthetic_accounts(tmp_path, monkeypatch, https_service):
    import re

    import httpx
    from fastapi.testclient import TestClient

    from app import migrations
    from tools.mobile_check import check_origin
    from tools.mobile_test_api import ADMIN_USERNAME, COUNSELOR_USERNAME, create_app, seed

    monkeypatch.setattr(db, "DB", tmp_path / "demo.sqlite3")
    counselor = seed("fake-counselor-password", preconfigured=False)
    monkeypatch.setenv("ADMIN_USERNAME", ADMIN_USERNAME)
    monkeypatch.setenv("ADMIN_PASSWORD", "fake-admin-password")
    monkeypatch.setenv("ADMIN_SECRET", "temporary-test-value")
    inactive = db.add_counselor("مشاور غیرفعال")
    with db.conn() as connection:
        connection.execute("UPDATE counselors SET active=0 WHERE id=?", (inactive,))
    student = -1600
    origin, cert, make_client = https_service
    with pytest.raises(httpx.ConnectError):
        check_origin(origin)
    monkeypatch.setattr(mobile_api, "BOT_USERNAME", "ApexRehearsalBot")
    with pytest.raises(ValueError, match="Telegram bot differs"):
        check_origin(origin, ca_file=cert)
    check_origin(origin, bot="ApexRehearsalBot", ca_file=cert, require_advisor=True)
    central = make_client()
    central_login = central.post("/admin/login", data={
        "username": ADMIN_USERNAME, "password": "fake-admin-password",
    }, follow_redirects=False)
    assert "secure" in central_login.headers["set-cookie"].lower()
    assert central_login.headers["cache-control"] == "no-store"
    assert central.get("/demo").status_code == 404
    assert central.post("/api/v1/mobile/auth/local", json={"code": "student-code"}).status_code == 404
    client = TestClient(create_app("student-code", telegram_id=student,
                                   operator_code="operator-code"),
                        base_url="http://127.0.0.1")
    login_path = "/api/v1/mobile/auth/local"
    login_data = {"code": "student-code"}
    assert client.post(login_path, json=login_data).status_code == 409
    assert "ثبت دانش‌آموز ساختگی" in client.get("/demo").text
    registration = {"action": "register", "first_name": "آرین", "last_name": "نمونه"}
    assert client.post("/demo", data={**registration, "code": "student-code"}).status_code == 403
    for _ in range(2):
        assert client.post("/demo", data={**registration, "code": "operator-code"},
                           follow_redirects=False).status_code == 303
    assert client.post(login_path, json=login_data).status_code == 200
    assert central.get("/api/v1/mobile/capabilities").json()["student_workflow_version"] == 17
    # Use the same challenge endpoints and approval helper called by the Telegram bot.
    challenge_path = "/api/v1/mobile/auth/challenge"
    challenge = central.post(challenge_path, json={"platform": "flutter"}).json()
    assert challenge["verification_url"].startswith("https://t.me/ApexRehearsalBot?start=")
    _, challenge_id, secret = challenge["verification_url"].split("start=", 1)[1].split("_")
    poll = f"{challenge_path}/{challenge_id}"
    assert central.post(poll, json={"secret": secret}).json() == {"status": "pending"}
    assert not mobile_api.approve_mobile_challenge(challenge_id, secret, student - 1)
    assert mobile_api.approve_mobile_challenge(challenge_id, secret, student)
    token = central.post(poll, json={"secret": secret}).json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}
    context = "/api/v1/mobile/student/counselor"
    assert central.get(context, headers=headers).json() == {"assignment": None, "plan": None}
    assignment_url = f"/admin/student/{student}/assign-counselor"
    anonymous = make_client()
    assert anonymous.post(assignment_url, data={"counselor_id": counselor},
                       follow_redirects=False).headers["location"] == "/admin/login"

    manager = central
    roster_url = "/admin/students?unassigned=true"
    student_link = f"/admin/student/{student}/reports"
    assert student_link in manager.get(roster_url).text
    assignment_form = manager.get(student_link)
    assignment_csrf = re.search(r'name="csrf" value="([^"]+)"', assignment_form.text)[1]
    assert manager.post(assignment_url, data={"counselor_id": counselor}).status_code == 403
    assert manager.post(assignment_url, data={
        "counselor_id": inactive, "csrf": assignment_csrf,
    }).status_code == 404
    assert manager.post(assignment_url, data={
        "counselor_id": counselor, "csrf": assignment_csrf,
    }, follow_redirects=False).status_code == 303
    assigned = central.get(context, headers=headers).json()["assignment"]
    assert assigned["name"] == "مشاور آزمایشی ترنم"
    assert student_link not in manager.get(roster_url).text
    assert assigned["name"] in manager.get("/admin/students").text

    counselor_web = make_client()
    portal = f"/counselor/student/{student}"
    feedback_path = "/api/v1/mobile/student/study-activities/feedback"
    assert central.get(feedback_path).status_code == 401
    assert counselor_web.post("/counselor/login", data={
        "username": COUNSELOR_USERNAME, "password": "fake-counselor-password",
    }, follow_redirects=False).status_code == 303
    csrf = re.search(r'name="csrf" value="([^"]+)"', counselor_web.get(portal).text)[1]
    assert counselor_web.post(f"{portal}/plan", data={
        "csrf": csrf, "title": "مرور", "schedule": "شنبه | 16:00 | 16:45 | زیست",
        "tasks": "2026-12-09 | مرور نمودار",
    }, follow_redirects=False).status_code == 303
    # Repeating the same assignment must preserve the published plan and its assignment ID.
    assert manager.post(assignment_url, data={
        "counselor_id": counselor, "csrf": assignment_csrf,
    }, follow_redirects=False).status_code == 303
    assert central.get(context, headers=headers).json()["assignment"] == assigned
    plan = central.get(context, headers=headers).json()["plan"]
    assert plan["received_at"] is None
    receipt_path = f"{context}/plans/{plan['id']}/receipt"
    assert central.post(receipt_path).status_code == 401
    assert central.post(f"{context}/plans/999/receipt", headers=headers).status_code == 404
    second = db.create_student({
        "telegram_id": student - 1, "first_name": "نمونه", "last_name": "دوم", "grade": "دهم",
    })
    other_challenge = central.post(challenge_path, json={"platform": "flutter"}).json()
    _, other_id, other_secret = other_challenge["verification_url"].split("start=", 1)[1].split("_")
    assert mobile_api.approve_mobile_challenge(other_id, other_secret, second["telegram_id"])
    other_token = central.post(f"{challenge_path}/{other_id}", json={"secret": other_secret}).json()["access_token"]
    other_headers = {"Authorization": f"Bearer {other_token}"}
    assert central.post(receipt_path, headers=other_headers).status_code == 404
    task_path = f"{context}/plans/{plan['id']}/tasks/0/complete"
    assert plan["tasks"][0]["title"] == "مرور نمودار"
    assert central.post(task_path, headers=other_headers).status_code == 404
    assert central.post(task_path.replace("/0/complete", "/9/complete"), headers=headers).status_code == 404
    for _ in range(2):
        assert central.post(task_path, headers=headers).json()["completed"] is True
    assert central.get(context, headers=headers).json()["plan"]["tasks"][0]["completed"] is True
    assert "مرور نمودار" in counselor_web.get(portal).text
    receipt = central.post(receipt_path, headers=headers).json()
    assert receipt["received_at"]
    assert central.post(receipt_path, headers=headers).json() == receipt
    assert "دریافت توسط دانش‌آموز تأیید شده" in counselor_web.get(portal).text

    from datetime import datetime, timedelta, timezone

    event = {
        "event_id": "demo-v16-report-001", "subject": "زیست", "activity_type": "study",
        "duration_minutes": 45, "test_count": 12,
        "created_at": (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat(),
    }
    submit = "/api/v1/mobile/student/study-activities/sync"
    assert central.post(submit, json={"activities": [event, event]}, headers=headers).json() == {
        "accepted_event_ids": [event["event_id"]],
    }
    # A reconnect uses a fresh TCP client and resends the same persisted ID.
    reconnected = make_client()
    replay = reconnected.post(submit, json={"activities": [event]}, headers=headers)
    assert replay.status_code == 200
    assert replay.json() == {"accepted_event_ids": [event["event_id"]]}
    # Rehearse the version 8 upgrade with an existing synced report in WAL.
    with db.conn() as connection:
        connection.execute("PRAGMA journal_mode=WAL")
        connection.execute("DROP TABLE mobile_coaching_requests")
        connection.execute("DROP TABLE mobile_equation_help")
        connection.execute("DROP TABLE mobile_advisor_attachments")
        connection.execute("DROP TABLE mobile_advisor_messages")
        connection.execute("DELETE FROM schema_migrations WHERE version>=9")
        connection.execute("INSERT OR IGNORE INTO schema_migrations(version) VALUES(8)")
        connection.commit()
        backup = migrations.backup_before_migration()
        with sqlite3.connect(backup) as snapshot:
            assert snapshot.execute("SELECT event_id FROM mobile_study_activities").fetchone()[0] == event["event_id"]
        assert migrations.migrate()
    coaching_path = f"{context}/coaching-requests"
    coaching = {"event_id": event["event_id"], "assignment_id": assigned["id"], "topic": "review"}
    assert central.post(coaching_path, json=coaching).status_code == 401
    assert central.post(coaching_path, json=coaching, headers=other_headers).status_code == 404
    assert central.post(coaching_path, json=coaching, headers=headers).json() == {"topic": "review"}
    assert central.post(coaching_path, json={**coaching, "topic": "plan"}, headers=headers).json() == {"topic": "review"}
    help_path = f"{context}/equation-help"
    help_request = {
        "event_id": "ab" * 16, "assignment_id": assigned["id"],
        "question_id": "brackets-1", "answer": 8, "hint_count": 1, "mistake_count": 2,
    }
    assert central.post(help_path, json=help_request).status_code == 401
    assert central.post(help_path, json=help_request, headers=other_headers).status_code == 404
    assert central.post(help_path, json={**help_request, "question_id": "unknown"}, headers=headers).status_code == 422
    for _ in range(2):
        assert central.post(help_path, json=help_request, headers=headers).json() == {
            "event_id": help_request["event_id"],
        }
    assert central.post(help_path, json={**help_request, "answer": 9}, headers=headers).status_code == 409
    help_portal = counselor_web.get(portal).text
    assert help_portal.count("2(x − 4) = 12") == 1
    assert "پاسخ: 8 · سرنخ: 1 · خطا: 2" in help_portal
    assert "درخواست کمک برای مرور" in counselor_web.get(portal).text
    assert "زیست" in counselor_web.get(portal).text
    # Send a small synthetic PCM/WAV report over the real TLS fixture.
    import base64
    import struct
    wav = struct.pack("<4sI4s4sIHHIIHH4sIh", b"RIFF", 38, b"WAVE", b"fmt ",
                      16, 1, 1, 16000, 32000, 2, 16, b"data", 2, 0)
    messages_path = f"{context}/messages"
    message_payload = {
        "assignment_id": assigned["id"], "event_id": "ce" * 16,
        "audio": base64.b64encode(wav).decode("ascii"),
        "text": "گزارش صوتی ساختگی",
    }
    assert central.post(messages_path, json=message_payload).status_code == 401
    assert central.post(messages_path, json=message_payload, headers=other_headers).status_code == 404
    assert central.post(messages_path, json={**message_payload, "audio": "AA=="}, headers=headers).status_code == 422
    assert central.post(messages_path, content=b"x" * 864_001, headers=headers).status_code == 413
    sent_ids = set()
    for _ in range(2):
        response = central.post(messages_path, json=message_payload, headers=headers)
        assert response.status_code == 200 and response.json()["event_id"] == message_payload["event_id"]
        sent_ids.add(response.json()["message_id"])
    assert len(sent_ids) == 1
    sent_id = sent_ids.pop()
    assert central.get(f"{messages_path}/{sent_id}/audio", headers=headers).content == wav
    assert central.post(messages_path, json={**message_payload, "text": "changed"}, headers=headers).status_code == 409
    thread = central.get(messages_path, headers=headers).json()["messages"]
    assert len(thread) == 1 and thread[0]["has_audio"] and "audio" not in thread[0]
    message_id = thread[0]["id"]
    audio_path = f"{portal}/messages/{message_id}/audio"
    assert anonymous.get(audio_path).status_code == 404
    voice = counselor_web.get(audio_path)
    assert voice.content == wav and voice.headers["cache-control"] == "no-store"
    assert f"messages/{message_id}/audio" in counselor_web.get(portal).text
    assert central.get(messages_path, headers=other_headers).json()["messages"] == []
    reply = {"assignment_id": assigned["id"], "reply_to": message_id, "event_id": "de" * 16,
             "text": "گزارش را شنیدم", "csrf": csrf}
    assert f"#message-{message_id}'" in counselor_web.get("/counselor").text
    assert counselor_web.post(f"{portal}/messages", data={**reply, "csrf": "invalid"}).status_code == 403
    for _ in range(2):
        assert counselor_web.post(f"{portal}/messages", data=reply, follow_redirects=False).status_code == 303
    thread = central.get(messages_path, headers=headers).json()["messages"]
    assert len(thread) == 2 and thread[0]["text"] == reply["text"]
    assert thread[0]["reply_to"] == message_id
    assert f"#message-{message_id}'" not in counselor_web.get("/counselor").text
    from app import advisor_messages

    # Three-minute ADTS envelope made from an actual synthetic AAC silence frame.
    aac_frame = base64.b64decode("//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==")
    aac = aac_frame * 2813
    assert advisor_messages.valid_audio(aac)
    assert not advisor_messages.valid_audio(aac + b"x")
    assert not advisor_messages.valid_audio(aac_frame * 2816)
    voice_reply = {**reply, "event_id": "aa" * 16, "text": ""}
    response = counselor_web.post(f"{portal}/messages", data=voice_reply,
        files={"audio": ("sample.aac", aac, "audio/aac")}, follow_redirects=False)
    assert response.status_code == 303
    item = central.get(messages_path, headers=headers).json()["messages"][0]
    download = f"{messages_path}/{item['id']}/audio"
    assert central.get(download, headers=other_headers).status_code == 404
    voice = central.get(download, headers=headers)
    assert voice.content == aac and voice.headers["content-type"] == "audio/aac"

    pdf = b"%PDF-1.4\n%%EOF\n"
    attachment = {"assignment_id": assigned["id"], "event_id": "af" * 16,
                  "attachment": base64.b64encode(pdf).decode("ascii")}
    assert central.post(messages_path, json=attachment, headers=headers).status_code == 200
    assert central.post(messages_path, json=attachment, headers=headers).status_code == 200
    item = central.get(messages_path, headers=headers).json()["messages"][0]
    assert item["attachment_type"] == "application/pdf"
    file_path = f"{portal}/messages/{item['id']}/attachment"
    assert anonymous.get(file_path).status_code == 404
    download = counselor_web.get(file_path)
    assert download.content == pdf and download.headers["content-disposition"].startswith("attachment")
    admin_reports = f"/admin/student/{student}/reports"
    assert anonymous.get(admin_reports, follow_redirects=False).headers["location"] == "/admin/login"
    assert counselor_web.get(admin_reports, follow_redirects=False).headers["location"] == "/admin/login"
    admin_view = manager.get(admin_reports)
    assert admin_view.headers["cache-control"] == "no-store"
    assert 'گزارش‌های Apex360' in admin_view.text
    assert 'دریافت تأیید شد' in admin_view.text
    assert admin_view.text.count('<td>زیست</td>') == 1
    assert '<td>45</td><td>12</td><td>ثبت نشده</td>' in admin_view.text
    assert '<td>زیست</td>' not in manager.get(f"/admin/student/{second['id']}/reports").text
    proposed = {**event, "event_id": "atomic-retry-report-01"}
    conflict = {**event, "duration_minutes": 46}
    assert central.post(submit, json={"activities": [proposed, conflict]}, headers=headers).status_code == 409
    with db.conn() as connection:
        assert connection.execute("SELECT COUNT(*) FROM mobile_study_activities").fetchone()[0] == 1
    message = {"event_id": event["event_id"], "message": "یک مرور کوتاه کافی است.", "csrf": csrf}
    assert counselor_web.post(f"{portal}/feedback", data={**message, "csrf": "invalid"}).status_code == 403
    assert counselor_web.post(f"/counselor/student/{second['id']}/feedback", data=message).status_code == 404
    assert counselor_web.post(f"{portal}/feedback", data=message, follow_redirects=False).status_code == 303
    assert f"href='{portal}#apex-reports'" not in counselor_web.get("/counselor").text
    assert central.get(feedback_path, headers=other_headers).json() == {"feedback": []}
    feedback = central.get(feedback_path, headers=headers).json()["feedback"]
    assert [(row["event_id"], row["message"]) for row in feedback] == [
        (event["event_id"], message["message"]),
    ]

    assert '<td>45</td><td>12</td><td>ثبت شده</td>' in manager.get(admin_reports).text

    # A counselor can start an exchange instead of waiting for a student reply.
    unthreaded = {**voice_reply, "event_id": "ba" * 16, "reply_to": ""}
    response = counselor_web.post(
        f"{portal}/messages", data=unthreaded,
        files={"audio": ("sample.aac", aac, "audio/aac")}, follow_redirects=False,
    )
    assert response.status_code == 303
    item = central.get(messages_path, headers=headers).json()["messages"][0]
    assert item["author"] == "counselor" and item["reply_to"] is None
    assert central.get(f"{messages_path}/{item['id']}/audio", headers=headers).content == aac

    meeting = {"starts": "2099-12-05T16:30", "assignment_id": message_payload["assignment_id"],
               "csrf": csrf, "action": "schedule"}
    url = f"{portal}/meetings"
    assert counselor_web.post(url, data={**meeting, "csrf": "bad"}).status_code == 403
    for _ in range(2):
        assert counselor_web.post(url, data=meeting, follow_redirects=False).status_code == 303
    assert central.get(context, headers=headers).json()["meetings"] == ["2099-12-05T13:00Z"]
    assert counselor_web.post(url, data={**meeting, "action": "cancel"}, follow_redirects=False).status_code == 303
    assert central.get(context, headers=headers).json()["meetings"] == []
    counselor_web.post(url, data=meeting)
    db.assign_counselor(student, db.add_counselor("مشاور دوم"))
    assert counselor_web.post(url, data=meeting).status_code == 404
    assert central.get(context, headers=headers).json()["meetings"] == []
    assert central.post(task_path, headers=headers).status_code == 404
    assert counselor_web.get(file_path).status_code == 404
    assert counselor_web.get(audio_path).status_code == 404
    assert central.post(messages_path, json=message_payload, headers=headers).status_code == 404
    assert central.get(messages_path, headers=headers).json()["messages"] == []
    assert central.post(help_path, json=help_request, headers=headers).status_code == 404
    assert "2(x − 4) = 12" not in counselor_web.get(portal).text
    assert central.post(coaching_path, json=coaching, headers=headers).status_code == 404
    assert counselor_web.post(f"{portal}/feedback", data=message).status_code == 404
    assert central.post(receipt_path, headers=headers).status_code == 404
    assert central.get("/api/v1/mobile/student/study-plan", headers=headers).json() == {"plan": None}
    assert central.get(feedback_path, headers=headers).json() == {"feedback": []}
    assert not migrations.migrate()


def test_center_issues_independent_account_and_runs_full_https_cycle(tmp_path, monkeypatch, https_service):
    import re
    from datetime import datetime, timezone

    from tools.mobile_test_api import ADMIN_USERNAME, COUNSELOR_USERNAME, seed

    monkeypatch.setattr(db, "DB", tmp_path / "independent.sqlite3")
    counselor = seed("fictional-counselor-password", preconfigured=False)
    monkeypatch.setenv("ADMIN_USERNAME", ADMIN_USERNAME)
    monkeypatch.setenv("ADMIN_PASSWORD", "fictional-administrator-password")
    monkeypatch.setenv("ADMIN_SECRET", "temporary-independent-test-secret")
    _, _, make_client = https_service
    manager, advisor, student, outsider = (make_client() for _ in range(4))
    enrollment = "/admin/student-accounts"
    fields = {"first_name": "ناهید", "last_name": "آزمایشی", "grade": "نهم"}
    assert outsider.post(enrollment, data={**fields, "csrf": "fake"},
                         follow_redirects=False).headers["location"] == "/admin/login"
    manager.post("/admin/login", data={
        "username": ADMIN_USERNAME, "password": "fictional-administrator-password",
    })
    form = manager.get(enrollment).text
    csrf = re.search(r'name="csrf" value="([^"]+)"', form)[1]
    stale_cookie = manager.cookies.get("session")
    assert manager.post(enrollment, data={**fields, "csrf": "fake"}).status_code == 403
    issued = manager.post(enrollment, data={**fields, "csrf": csrf})
    assert issued.status_code == 200 and issued.headers["cache-control"] == "no-store"
    replay = outsider.post(enrollment, data={**fields, "csrf": csrf},
                           headers={"Cookie": f"session={stale_cookie}"})
    assert replay.status_code == 409
    code, temporary = re.findall(r"<bdi>([^<]+)</bdi>", issued.text)
    student_id = int(re.search(r"/admin/student/(\d+)/reports", issued.text)[1])
    admin_reports = f"/admin/student/{student_id}/reports"
    manager_form = manager.get(admin_reports).text
    assignment_csrf, credential_csrf = re.findall(r'name="csrf" value="([^"]+)"', manager_form)[:2]
    assert temporary not in manager_form
    assert manager.post(f"/admin/student/{student_id}/assign-counselor", data={
        "counselor_id": counselor, "csrf": assignment_csrf,
    }, follow_redirects=False).status_code == 303
    assert manager.post(f"/admin/student/{student_id}/service-access", data={
        "plan_code": "Pro", "days": 30, "csrf": credential_csrf,
    }, follow_redirects=False).status_code == 303

    api = "/api/v1/mobile"
    login = f"{api}/auth/student-code"
    activate = {"code": code, "password": temporary}
    persistent = "fictional-student-password"
    invalid = student.post(login, json={**activate, "new_password": "reject-me"})
    assert invalid.status_code == 422 and "reject-me" not in invalid.text
    assert student.post(login, json={**activate, "password": "incorrect"}).status_code == 401
    assert student.post(login, json=activate).json() == {"status": "password_change_required"}
    result = student.post(login, json={**activate, "new_password": persistent})
    assert result.status_code == 200
    tokens = result.json()
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    assert student.post(login, json=activate).status_code == 401
    assert student.get(f"{api}/student/profile", headers=headers).json()["student_id"] == student_id

    advisor.post("/counselor/login", data={
        "username": COUNSELOR_USERNAME, "password": "fictional-counselor-password",
    })
    portal = f"/counselor/student/{student_id}"
    portal_csrf = re.search(r'name="csrf" value="([^"]+)"', advisor.get(portal).text)[1]
    assert advisor.post(f"{portal}/plan", data={
        "title": "برنامه مستقل", "schedule": "شنبه | 16:00 | 16:45 | ریاضی", "csrf": portal_csrf,
    }, follow_redirects=False).status_code == 303
    context = f"{api}/student/counselor"
    plan = student.get(context, headers=headers).json()
    assert plan["plan"]["title"] == "برنامه مستقل"
    assignment = str(plan["assignment"]["id"])
    assert student.post(f"{context}/plans/{plan['plan']['id']}/receipt", headers=headers).status_code == 200
    assert advisor.post(f"{portal}/messages", data={
        "assignment_id": assignment, "csrf": portal_csrf, "event_id": "51" * 16,
        "text": "پیام ساختگی مشاور",
    }, follow_redirects=False).status_code == 303
    messages = f"{context}/messages"
    incoming = student.get(messages, headers=headers).json()["messages"][0]
    assert incoming["text"] == "پیام ساختگی مشاور"
    assert outsider.get(messages).status_code == 401
    outbound = {"assignment_id": int(assignment), "event_id": "52" * 16, "text": "پاسخ ساختگی دانش‌آموز"}
    assert student.post(messages, json=outbound, headers=headers).status_code == 200
    assert "پاسخ ساختگی دانش‌آموز" in advisor.get(portal).text

    receipt = f"{messages}/{incoming['id']}/read"
    assert outsider.post(receipt).status_code == 401
    assert student.post(receipt, headers=headers).json() == {"read": True}
    assert student.post(receipt, headers=headers).json() == {"read": True}
    oldest = incoming["id"]
    student_message = student.get(messages, headers=headers).json()["messages"][0]["id"]
    assert student.post(f"{messages}/{student_message}/read", headers=headers).status_code == 404
    advisor_receipt = f"{portal}/messages/{student_message}/read"
    assert advisor.post(advisor_receipt, data={"csrf": "invalid"}).status_code == 403
    assert advisor.post(advisor_receipt, data={"csrf": portal_csrf}).status_code == 303
    assert all(m["read_at"] for m in student.get(messages, headers=headers).json()["messages"])
    with db.conn() as connection:
        connection.executemany(
            """INSERT INTO mobile_advisor_messages(assignment_id,event_id,author,text)
               VALUES (?,?,'counselor',?)""",
            [(int(assignment), f"{i:032x}", f"fixture {i}") for i in range(65)],
        )
    first = student.get(messages, headers=headers).json()
    assert len(first["messages"]) == 60
    cursor = first["next_before"]
    second = student.get(messages, params={"before": cursor}, headers=headers).json()
    ids = [row["id"] for row in first["messages"] + second["messages"]]
    assert len(ids) == len(set(ids)) == 67 and ids[-1] == oldest
    assert second["next_before"] is None
    assert f"?before={cursor}#messages" in advisor.get(portal).text
    link = f"{portal}?before={student_message + 1}#message-{student_message}"
    assert link in advisor.get("/counselor").text
    assert f"id='message-{student_message}'" in advisor.get(link).text

    event = {"event_id": "offline-independent-39", "subject": "ریاضی پذیرش مستقل",
             "activity_type": "study", "duration_minutes": 29, "test_count": 4,
             "created_at": datetime.now(timezone.utc).isoformat()}
    for client in (student, make_client()):
        response = client.post(f"{api}/student/study-activities/sync", json={"activities": [event]}, headers=headers)
        assert response.json() == {"accepted_event_ids": [event["event_id"]]}
    report = manager.get(admin_reports).text
    assert report.count(event["subject"]) == 1 and "Pro" in report

    refresh = f"{api}/auth/refresh"
    rotated = student.post(refresh, json={"refresh_token": tokens["refresh_token"]}).json()
    recovered = manager.post(f"/admin/student/{student_id}/credentials", data={"csrf": credential_csrf})
    assert re.findall(r"<bdi>([^<]+)</bdi>", recovered.text)[0] == code
    assert student.post(refresh, json={"refresh_token": rotated["refresh_token"]}).status_code == 401
    assert student.post(login, json={"code": code, "password": persistent}).status_code == 401
