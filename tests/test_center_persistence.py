"""A local HTTPS rehearsal using only generated credentials and a disposable center."""
from contextlib import contextmanager, closing
from datetime import datetime, timezone
from pathlib import Path
import re
import secrets
import socket
import sqlite3
import ssl
import subprocess
import sys
import time
import uuid

import httpx
import pytest

from tools.mobile_conference import certificate

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = "https://127.0.0.1"
API = "/api/v1/mobile"


def cli(env, *args, failure=False):
    result = subprocess.run([sys.executable, "-m", "tools.apex_center", *args], env=env,
                            cwd=ROOT, timeout=100, capture_output=True, text=True)
    assert (result.returncode != 0) == failure, result.stderr[-350:]
    return result.stderr


@contextmanager
def center(env, folder):
    cert, key = certificate(folder)
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    command = """
import os, sys, uvicorn
from tools.apex_center import settings, secure_app
os.umask(0o077)
uvicorn.run(secure_app(*settings()), host="127.0.0.1", port=int(sys.argv[1]),
            ssl_certfile=sys.argv[2], ssl_keyfile=sys.argv[3], access_log=False)
"""
    proc = subprocess.Popen([sys.executable, "-c", command, str(port), str(cert), str(key)],
                            cwd=ROOT, env=env)
    try:
        for _ in range(250):
            assert proc.poll() is None
            with socket.socket() as probe:
                if probe.connect_ex(("127.0.0.1", port)) == 0:
                    break
            time.sleep(.1)
        else:
            pytest.fail("No HTTPS listener")
        tls = ssl.create_default_context(cafile=str(cert))

        def client():
            return httpx.Client(base_url=f"{ORIGIN}:{port}", verify=tls, trust_env=False,
                                headers={"Host": "127.0.0.1", "Origin": ORIGIN}, timeout=10)
        yield client
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


def csrf(page):
    return re.search(r'name="csrf" value="([^"]+)"', page.text)[1]


def test_empty_center_persists_after_restart_and_encrypted_restore(tmp_path):
    folder, restored = tmp_path / "center", tmp_path / "restored"
    for path in (folder, restored):
        path.mkdir(mode=0o700)
    env = dict(APEX_CENTER_DATA=str(folder), APEX_CENTER_ID=str(uuid.uuid4()),
               APEX_CENTER_ORIGIN=ORIGIN, ADMIN_USERNAME="fixture",
               ADMIN_PASSWORD=secrets.token_urlsafe(32), ADMIN_SECRET=secrets.token_urlsafe(48))
    cli({**env, "APEX_STAGING_EPHEMERAL": "1"}, "init", failure=True)
    cli({**env, "DATABASE_PATH": str(tmp_path / "unrelated")}, "init", failure=True)
    assert "No automatic initialization" in cli(env, "serve", failure=True)
    cli(env, "init")
    assert "empty directory" in cli(env, "init", failure=True)
    assert "Wrong center" in cli({**env, "APEX_CENTER_ID": str(uuid.uuid4())}, "serve", failure=True)
    archive = tmp_path / "center.apex"
    backup_env = {"APEX_CENTER_DATA": str(folder), "APEX_CENTER_ID": env["APEX_CENTER_ID"],
                  "APEX_BACKUP_KEY": secrets.token_hex(32)}
    with center(env, tmp_path) as client, client() as manager, client() as advisor, client() as phone:
        from tools.mobile_check import check_contract
        check_contract(phone, "", True, True, True)
        assert phone.get(API + "/health").json()["ok"]
        assert phone.get(API + "/capabilities").json()["authentication"] == "student-code"
        # Browsers may send Origin: null for HTML forms under no-referrer.
        for endpoint in ("/admin/login", "/counselor/login", "/family/login"):
            screen = phone.get(endpoint)
            assert screen.status_code == 200 and screen.headers["referrer-policy"] == "same-origin"
            assert phone.post(endpoint, headers={"Origin": "null"}).status_code == 403
        assert phone.get("/docs").status_code == 404
        assert phone.get(API + "/health", headers={"Host": "other.invalid"}).status_code == 400
        assert phone.get(API + "/student/counselor").status_code == 401
        auth = {"username": "fixture", "password": env["ADMIN_PASSWORD"]}
        assert manager.post("/admin/login", data=auth, headers={"Origin": "https://outside.invalid"}).status_code == 403
        response = manager.post("/admin/login", data=auth)
        assert response.status_code == 303
        assert all(v in response.headers["set-cookie"].lower() for v in ("secure", "httponly", "samesite=strict"))
        assert manager.post("/admin/counselors/add", data={"name": "Fixture advisor"}).status_code == 303
        advisor_login = {"username": "fixture-advisor", "password": secrets.token_hex(24)}
        with closing(sqlite3.connect(folder / "center.sqlite3")) as conn:
            counselor = conn.execute("SELECT id FROM counselors WHERE name='Fixture advisor'").fetchone()[0]
            assert conn.execute("SELECT COUNT(*) FROM students").fetchone()[0] == 0
        assert manager.post("/admin/counselors/account", data={**advisor_login, "counselor_id": counselor}).status_code == 303
        assert advisor.post("/counselor/login", data=advisor_login).status_code == 303
        enrollment = "/admin/student-accounts"
        issued = manager.post(enrollment, data={"csrf": csrf(manager.get(enrollment)),
                              "first_name": "Test", "last_name": "Fixture", "grade": "9"})
        code, password = re.findall(r"<bdi>([^<]+)</bdi>", issued.text)
        sid = int(re.search(r"/admin/student/(\d+)/reports", issued.text)[1])
        reports = f"/admin/student/{sid}/reports"
        assigned = manager.post(f"/admin/student/{sid}/assign-counselor", data={
            "counselor_id": counselor, "csrf": csrf(manager.get(reports))})
        assert assigned.status_code == 303
        changed = f"/admin/student/{sid}/curriculum"
        form = manager.get(reports).text.split(f'action="{changed}"')[1].split('</form>')[0]
        profile = dict(re.findall(r'name="(csrf|revision)" value="([^"]+)"', form))
        profile.update(grade="۱۰",track="تجربی")
        assert manager.post(changed,data={**profile, "csrf":"wrong"}).status_code==403
        assert manager.post(changed,data=profile).status_code==303
        assert manager.post(changed,data={**profile, "grade":"۹"}).status_code==409
        with closing(sqlite3.connect(folder / "center.sqlite3")) as conn:
            assert conn.execute("SELECT COUNT(*) FROM audit_logs WHERE entity_id=? AND action='curriculum_change'",(str(sid),)).fetchone()[0]==1
        portal = f"/counselor/student/{sid}"
        token = csrf(advisor.get(portal))
        assert advisor.post(portal + "/plan", data={"csrf": token, "title": "Synthetic plan",
                            "family_advice": "Family-only advice <sample>",
                            "schedule": "شنبه | 16:00 | 16:45 | ریاضی"}).status_code == 303
        permanent = secrets.token_hex(20)
        activation = phone.post(API + "/auth/student-code", json={
            "code": code, "password": password, "new_password": permanent})
        headers = {"Authorization": "Bearer " + activation.json()["access_token"]}
        student_profile=phone.get(API+"/student/profile",headers=headers).json()
        assert (student_profile["grade"],student_profile["track"])==("۱۰","تجربی")
        context = API + "/student/counselor"
        plan = phone.get(context, headers=headers).json()["plan"]
        assert plan["title"] == "Synthetic plan"
        assert phone.post(f"{context}/plans/{plan['id']}/receipt", headers=headers).status_code == 200
        event = {"event_id": "center-test-event-1001", "subject": "ریاضی پذیرش مستقل",
                 "activity_type": "study", "duration_minutes": 29, "test_count": 4,
                 "created_at": datetime.now(timezone.utc).isoformat()}
        sync = API + "/student/study-activities/sync"
        assert phone.post(sync, headers=headers, json={"activities": [event]}).status_code == 200
        # Simulate a missing volume and an unrelated replacement while the API
        # is serving. A stale green health check would mislead the handset.
        store = folder / "center.sqlite3"
        detached = folder / "detached.sqlite3"
        store.rename(detached)
        try:
            for endpoint in ("/health", "/capabilities"):
                error = phone.get(API + endpoint)
                assert error.status_code == 503 and error.headers["retry-after"] == "30"
                assert error.json() == {"detail": "center_unavailable"}
            assert phone.post(sync, headers=headers, json={"activities": [event]}).status_code == 503
            assert not store.exists()
            with closing(sqlite3.connect(store)) as other, other:
                store.chmod(0o600)
                other.execute("CREATE TABLE apex_center_identity(id TEXT PRIMARY KEY)")
                other.execute("INSERT INTO apex_center_identity VALUES('wrong-center')")
            assert manager.get(reports).status_code == 503
            assert phone.get(API + "/health").status_code == 503
        finally:
            detached.replace(store)
        assert phone.get(API + "/health").status_code == 200
        assert phone.post(sync, headers=headers, json={"activities": [event]}).status_code == 200
        assert event["subject"] in advisor.get(portal).text
        assert manager.get(reports).text.count(event["subject"]) == 1
        assert advisor.post(portal + "/feedback", data={"csrf": token, "event_id": event["event_id"],
                            "message": "Synthetic feedback"}).status_code == 303
        grant = f"/admin/student/{sid}/family-access"
        html = manager.get(reports).text
        consent_form = html.split(f'action="{grant}"')[1].split('</form>')[0]
        access = {"csrf": re.search(r'name="csrf" value="([^"]+)"', consent_form)[1],
                  "action": "grant", "consent": "verified"}

        def invite():
            issued = manager.post(grant, data=access)
            assert issued.status_code == 200 and issued.headers["cache-control"] == "no-store"
            return re.search(r"<bdi>([A-Za-z0-9_-]{24})</bdi>", issued.text)[1]

        with client() as family, client() as stranger:
            assert family.get("/family").status_code == 303
            assert family.post(grant, data=access).status_code == 303
            assert manager.post(grant, data={**access, "consent": ""}).status_code == 403
            assert manager.post(grant, data={**access, "csrf": "bad"}).status_code == 403
            ticket = invite()
            assert family.post("/family/login", data={"code": ticket},
                               headers={"Origin": "https://other.invalid"}).status_code == 403
            assert family.post("/family/login", data={"code": ticket}).status_code == 303
            assert stranger.post("/family/login", data={"code": ticket}).status_code == 401
            assert family.get(reports).status_code == 303
            assert family.get(portal).status_code == 303
            assert family.get(context).status_code == 401
            result = family.get("/family?student_id=999")
            assert result.status_code == 200 and result.headers["cache-control"] == "no-store"
            assert "۲۹ دقیقه مطالعه · ۴ تست" in result.text and "۰ از ۴۵ دقیقه" in result.text
            assert "Family-only advice &lt;sample&gt;" in result.text
            for private in (event["subject"], "Synthetic feedback", "Synthetic plan", code, permanent):
                assert private not in result.text
            assert manager.post(grant, data={**access, "action": "revoke"}).status_code == 303
            assert family.get("/family").status_code == 303
            assert family.post("/family/login", data={"code": invite()}).status_code == 303
            assert family.post("/family/logout").status_code == 303
            assert family.get("/family").status_code == 303
            expired = invite()
            with closing(sqlite3.connect(store)) as connection, connection:
                connection.execute("UPDATE family_report_access SET expires_at=0")
            assert family.post("/family/login", data={"code": expired}).status_code == 401
            assert family.post("/family/login", data={"code": invite()}).status_code == 303
            with closing(sqlite3.connect(store)) as connection, connection:
                connection.execute("UPDATE student_counselor_assignments SET active=0 WHERE student_id=?", (sid,))
            assert family.get("/family").status_code == 303
            with closing(sqlite3.connect(store)) as connection, connection:
                connection.execute("UPDATE student_counselor_assignments SET active=1 WHERE student_id=?", (sid,))
            outstanding = invite()
        cli(backup_env, "backup", "--archive", str(archive))
        assert b"Synthetic feedback" not in archive.read_bytes()
    feedback = API + "/student/study-activities/feedback"
    with center(env, tmp_path) as client, client() as phone, client() as manager:
        assert phone.post(sync, headers=headers, json={"activities": [event]}).status_code == 200
        assert phone.get(feedback, headers=headers).json()["feedback"][0]["message"] == "Synthetic feedback"
        assert phone.get(feedback, headers=headers, params={"day":"2026-12-13"}).status_code == 422
        assert phone.get(feedback, headers=headers, params={"day":"2026-12-13","ref":"p-other"}).json()["feedback"] == []
        assert phone.get(feedback, params={"day":"2026-12-13","ref":"p-other"}).status_code == 401
        assert manager.post("/admin/login", data=auth).status_code == 303
        assert manager.get(reports).text.count(event["subject"]) == 1
    recovery = {**backup_env, "APEX_CENTER_DATA": str(restored)}
    damaged = tmp_path / "damaged.apex"
    data = bytearray(archive.read_bytes())
    data[-1] ^= 1
    damaged.write_bytes(data)
    assert "authentication failed" in cli(recovery, "restore", "--archive", str(damaged), failure=True)
    assert not list(restored.iterdir())
    cli(recovery, "restore", "--archive", str(archive))
    cli(recovery, "restore", "--archive", str(archive), failure=True)
    with center({**env, "APEX_CENTER_DATA": str(restored)}, tmp_path) as client, client() as phone:
        assert phone.get(feedback, headers=headers).status_code == 401
        assert phone.post("/family/login", data={"code": outstanding}).status_code == 401
        fresh = phone.post(API + "/auth/student-code", json={"code": code, "password": permanent})
        new_headers = {"Authorization": "Bearer " + fresh.json()["access_token"]}
        assert phone.get(feedback, headers=new_headers).json()["feedback"][0]["message"] == "Synthetic feedback"


def test_center_iran_week_offline_backfill_and_followup():
    from app import db

    # 20:30 UTC on Friday is the start of Saturday in Tehran. Use a fixed
    # SQLite clock for this regression without changing the host or server.
    with closing(sqlite3.connect(":memory:")) as c:
        c.row_factory = sqlite3.Row
        c.execute("""CREATE TABLE mobile_study_activities(
            student_id INTEGER, duration_minutes INTEGER, test_count INTEGER,
            client_created_at TEXT, live_json TEXT)""")
        c.executemany("INSERT INTO mobile_study_activities VALUES(?,?,?,?,?)", [
            (1, 31, 6, "2026-12-18T20:30:01Z", ""),
            (1, 10, 4, "2026-12-18T20:29:59Z", None),
            (1, 17, 1, "2026-12-19T08:30:00Z", '{"day":"2026-12-13"}'),
            (1, 15, 2, "2026-12-19T08:29:00Z", '{"day":"2026-12-19"}'),
            (1, 99, 2, "2026-12-19T09:30:00Z", ""),
            (1, 77, 3, "2026-12-19T08:00:00Z", '{"day":"2026-12-20"}'),
            (2, 20, 2, "2026-12-06T09:00:00Z", ""),
            (3, 60, 2, "2026-12-05T09:00:00Z", ""),
            *[(1, 50, 1, f"2026-12-{day:02d}T12:00:00Z", "") for day in range(6, 11)]
        ])
        sql = db.MOBILE_WEEK_SQL.replace("'now'", "'2026-12-19T09:00:00Z'")
        rows = {r["student_id"]: r for r in c.execute(sql)}
    assert set(rows) == {1, 2}
    one = rows[1]
    assert (one["calendar_minutes"], one["minutes"], one["study_days"]) == (46, 73, 3)
    assert (one["tests"], one["reports"], one["prior_days"], one["prior_minutes"]) == (13, 4, 5, 250)
    reason = db.mobile_followup_reason(one)
    assert "5 به 3" in reason and "250 به 73" in reason
    assert rows[2]["reports"] == 0 and "بدون گزارش" in db.mobile_followup_reason(rows[2])
    assert "بدون گزارش" in db.mobile_followup_reason(None)
    assert not db.mobile_followup_reason(dict(one, prior_days=2))
    assert not db.mobile_followup_reason(dict(one, minutes=190, study_days=4))


def test_pilot_ten_students_two_counselors(tmp_path):
    """Use only the loopback center, including its real portals, HTTPS and storage."""
    import base64
    import hashlib
    import math
    import struct
    from concurrent.futures import ThreadPoolExecutor
    from contextlib import ExitStack
    from zoneinfo import ZoneInfo
    from app.counselor_portal import PLAN_DAYS

    folder = tmp_path / "pilot"
    folder.mkdir(mode=0o700)
    env = dict(APEX_CENTER_DATA=str(folder), APEX_CENTER_ID=str(uuid.uuid4()),
               APEX_CENTER_ORIGIN=ORIGIN, ADMIN_USERNAME="pilot",
               ADMIN_PASSWORD=secrets.token_urlsafe(34), ADMIN_SECRET=secrets.token_urlsafe(48))
    cli(env, "init")
    with center(env, tmp_path) as client, client() as manager, ExitStack() as stack:
        assert manager.get("/admin/pilot?download=true").status_code == 303
        assert manager.post("/admin/login", data={"username":"pilot","password":env["ADMIN_PASSWORD"]}).status_code == 303
        card = manager.get("/admin/pilot?download=true")
        pin = hashlib.sha256(card.content).hexdigest()[:16].upper()
        assert pin in manager.get("/admin/pilot").text.replace(" ", "")
        assert card.json() == {"version":1,"center":env["APEX_CENTER_ID"],"origin":ORIGIN}
        assert manager.get(API + "/health",headers={"X-Apex-Center":"mismatch"}).status_code == 409
        coaches = []
        for i in range(2):
            name = f"Pilot coach {i}"
            assert manager.post("/admin/counselors/add", data={"name":name}).status_code == 303
            with closing(sqlite3.connect(folder/"center.sqlite3")) as c:
                cid = c.execute("SELECT id FROM counselors WHERE name=?", (name,)).fetchone()[0]
            login = {"username":f"pilot{i}", "password":secrets.token_hex(18)}
            assert manager.post("/admin/counselors/account", data={**login,"counselor_id":cid}).status_code == 303
            coach = stack.enter_context(client())
            assert coach.post("/counselor/login",data=login).status_code == 303
            assert coach.get("/admin/pilot?download=true").status_code == 303
            coaches.append((cid,coach))
        enroll = "/admin/student-accounts"
        roster = []
        day = datetime.now(ZoneInfo("Asia/Tehran")).date()
        weekday = PLAN_DAYS[(day.weekday()+2)%7]
        ctx = API + "/student/counselor"
        for i in range(10):
            cid, coach = coaches[i%2]
            other = coaches[1-i%2][1]
            name = f"Mock{i:02}"
            issued = manager.post(enroll, data={"csrf":csrf(manager.get(enroll)), "first_name":name,
                                  "last_name":"Pilot","grade":"۱۰","track":"تجربی"})
            code, password = re.findall(r"<bdi>([^<]+)</bdi>", issued.text)
            sid = int(re.search(r"/admin/student/(\d+)/reports", issued.text)[1])
            admin_view = f"/admin/student/{sid}/reports"
            portal = f"/counselor/student/{sid}"
            assert manager.post(f"/admin/student/{sid}/assign-counselor",
                 data={"csrf":csrf(manager.get(admin_view)), "counselor_id":cid}).status_code == 303
            token = csrf(coach.get(portal))
            assert name not in other.get(portal).text
            plan = {"csrf":token,"title":name,"schedule":f"{weekday} | 14:00 | 14:40 | شیمی | {name} | 8 | 3"}
            assert coach.post(portal + "/plan", data=plan).status_code == 303
            phone = stack.enter_context(client())
            phone.headers["X-Apex-Center"] = card.json()["center"]
            assert phone.get(API+"/capabilities").json()["center_id"] == card.json()["center"]
            auth = phone.post(API+"/auth/student-code",json={"code":code,"password":password,
                              "new_password":secrets.token_hex(16)})
            assert auth.status_code == 200
            phone.headers["Authorization"]="Bearer " + auth.json()["access_token"]
            received = phone.get(ctx).json()
            assert received["plan"]["title"] == name
            pid = received["plan"]["id"]
            assert phone.post(f"{ctx}/plans/{pid}/receipt").status_code == 200
            event = dict(event_id=secrets.token_hex(16), subject="شیمی", activity_type="study",
                         duration_minutes=25+i, test_count=6, created_at=datetime.now(timezone.utc).isoformat(),
                         live=dict(day=day.isoformat(),ref=f"c-{pid}-0",minutes=40,tests=8,written=3,answered=2))
            roster.append((phone,coach,other,portal,admin_view,token,received["assignment"]["id"],event,name))

        def replay(row):
            phone, *_, event, name = row
            for _ in range(2):
                response = phone.post(API+"/student/study-activities/sync",json={"activities":[event]})
                assert response.json() == {"accepted_event_ids":[event["event_id"]]}
            return name

        with ThreadPoolExecutor(max_workers=10) as pool:
            assert len(set(pool.map(replay,roster))) == 10
        aac = base64.b64decode("//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==") * 16
        for i,(phone,coach,other,portal,admin_view,token,aid,event,name) in enumerate(roster):
            assert manager.get(admin_view).text.count("شیمی")==1
            assert f"{25+i} دقیقه" in coach.get(portal).text
            assert coach.post(portal+"/feedback",data={"csrf":token, "event_id":event["event_id"],
                         "message":"Review "+name}).status_code==303
            feedback = phone.get(API+"/student/study-activities/feedback").json()["feedback"]
            assert [f["message"] for f in feedback]==["Review "+name]
            wave = b"".join(struct.pack("<h",int(3000*math.sin(2*math.pi*(300+i*30)*n/16000))) for n in range(16000))
            wav = struct.pack("<4sI4s4sIHHIIHH4sI",b"RIFF",len(wave)+36,b"WAVE",b"fmt ",16,1,1,16000,
                              32000,2,16,b"data",len(wave))+wave
            msg = {"assignment_id":aid,"event_id":secrets.token_hex(16),"text":name,
                   "audio":base64.b64encode(wav).decode("ascii")}
            sent=phone.post(ctx+"/messages",json=msg).json()["message_id"]
            assert phone.post(ctx+"/messages",json=msg).json()["message_id"]==sent
            voice = f"{portal}/messages/{sent}/audio"
            assert coach.get(voice).content == wav and other.get(voice).status_code==404
            assert roster[(i+1)%10][0].get(f"{ctx}/messages/{sent}/audio").status_code==404
            reply = {"assignment_id":aid,"reply_to":sent,"csrf":token,"event_id":secrets.token_hex(16),"text":"OK "+name}
            assert coach.post(portal+"/messages", data=reply, files={"audio":("v.aac",aac,"audio/aac")}).status_code==303
            thread = phone.get(ctx+"/messages").json()["messages"]
            assert [m["text"] for m in thread] == ["OK "+name,name]
            assert phone.get(f"{ctx}/messages/{thread[0]['id']}/audio").content==aac
        overview = manager.get("/admin/pilot").text
        assert overview.count("data-pilot-student=") == 10
        assert "10 حساب مستقل · 10 رمز فعال · 2 مشاور" in overview
        assert "10 تأیید دریافت آخرین برنامه" in overview
        assert "OK Mock" not in overview and "Review Mock" not in overview
        for minutes in range(25,35):
            assert f"<td>{minutes}</td><td>{minutes}</td><td>2</td>" in overview
        assert overview.count("<td>1</td><td>0</td><td>1</td>") == 10
        with closing(sqlite3.connect(folder/"center.sqlite3")) as c:
            assert c.execute("SELECT count(*),sum(duration_minutes) FROM mobile_study_activities").fetchone()==(10,295)
            assert c.execute("SELECT count(*) FROM mobile_report_feedback").fetchone()==(10,)
        assert coaches[0][1].get("/admin/pilot?download=true").status_code == 303
        assert manager.post("/admin/logout", headers={"Origin": "https://other.invalid"}).status_code == 403
        assert manager.get("/admin/pilot").status_code == 200
        assert manager.post("/admin/logout").status_code == 303
        assert manager.get("/admin/pilot?download=true").status_code == 303
