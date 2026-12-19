"""Mobile authentication and student-scoped Apex360 service endpoints."""
import base64
import binascii
import hashlib
import json
import os
import re
import secrets
from typing import Literal
from contextlib import closing
from threading import BoundedSemaphore
from datetime import date, datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Header, Query, Request, Response
from pydantic import BaseModel, Field, ValidationError
from starlette.concurrency import run_in_threadpool

from . import advisor_messages, db, student_credentials

def _disable_caching(response: Response):
    response.headers["Cache-Control"] = "no-store"


router = APIRouter(prefix="/api/v1/mobile", tags=["mobile-app"], dependencies=[Depends(_disable_caching)])
BOT_USERNAME = os.getenv("APEX_TELEGRAM_BOT_USERNAME") or "TaranomHamDeliBot"
if not re.fullmatch(r"[a-zA-Z0-9_]{2,29}[bB][oO][tT]", BOT_USERNAME):
    raise ValueError("APEX_TELEGRAM_BOT_USERNAME must be a Telegram bot username")
CHALLENGE_TTL_MINUTES = 5
ACCESS_TTL_MINUTES = 15
REFRESH_TTL_DAYS = 30
PASSWORD_CHECKS = BoundedSemaphore(4)


def _hash(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def _utcnow():
    return datetime.now(timezone.utc)


class ChallengeRequest(BaseModel):
    platform: str = "mobile"


class RefreshRequest(BaseModel):
    refresh_token: str


class LogoutRequest(BaseModel):
    refresh_token: str


class ChallengePollRequest(BaseModel):
    secret: str


def _new_session(c, telegram_id: int, *, independent=False):
    access = secrets.token_urlsafe(32)
    refresh = secrets.token_urlsafe(48)
    now = _utcnow()
    access_exp = now + timedelta(minutes=ACCESS_TTL_MINUTES)
    refresh_exp = now + timedelta(days=REFRESH_TTL_DAYS)
    c.execute(
        """INSERT INTO mobile_sessions
           (telegram_id,access_token_hash,refresh_token_hash,access_expires_at,
            refresh_expires_at,created_at)
           VALUES(?,?,?,?,?,?)""",
        (telegram_id, _hash(access), _hash(refresh), access_exp.isoformat(),
         refresh_exp.isoformat(), now.isoformat()),
    )
    if independent:
        c.execute("UPDATE mobile_sessions SET independent=1 WHERE access_token_hash=?", (_hash(access),))
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "Bearer",
        "expires_in": ACCESS_TTL_MINUTES * 60,
        "refresh_expires_at": refresh_exp.isoformat(),
    }


@router.get("/health")
def mobile_health():
    return {"ok": True, "service": "taranom-mobile-api", "api_version": 1}


@router.get("/capabilities")
def mobile_capabilities(request: Request):
    code_only = getattr(request.app.state, "student_code_only", False)
    return {
        "api_version": 1,
        **({"center_id": request.app.state.center_id} if hasattr(request.app.state, "center_id") else {}),
        "minimum_client_version": "0.1.0",
        "roles": ["student"],
        "student_workflow_version": 17,
        "counselor_assignment": True,
        "plan_receipts": True,
        "report_feedback": True,
        "coaching_requests": True,
        "equation_help": True,
        "advisor_messages": True,
        "advisor_aac": True,
        "plan_tasks": True,
        "authentication": "student-code" if code_only else "telegram-deep-link-approval",
        "student_code_auth": True,
        "telegram_bot_username": None if code_only else BOT_USERNAME,
        "personal_plan_sync": True,
        "offline": {
            "downloadable_study_plans": True,
            "downloadable_assessments": False,
            "assessment_answer_queue": False,
            "daily_report_queue": True,
            "mood_checkin_queue": False,
            "automatic_sync": True,
        },
        "planned_offline_features": [
            "downloadable_assessments", "assessment_answer_queue",
            "mood_checkin_queue",
        ],
        "online_only": ["live_messaging", "ai_analysis", "push_notification_delivery"],
    }


class StudentCodeLogin(BaseModel):
    code: str = Field(min_length=1, max_length=32)
    password: str = Field(min_length=1, max_length=128)
    new_password: str | None = Field(default=None, min_length=12, max_length=128)


@router.post("/auth/student-code")
async def student_code_login(request: Request):
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > 4096:
            raise HTTPException(413, "credentials_too_large")
        body.extend(chunk)
    try:
        payload = StudentCodeLogin.model_validate_json(body)
    except ValidationError:
        raise HTTPException(422, "invalid_credential_form") from None
    return await run_in_threadpool(_student_code_login, payload)


def _student_code_login(payload):
    code = payload.code.strip().upper()
    if not re.fullmatch(r"APX-[0-9A-F]{16}", code):
        raise HTTPException(401, "invalid_student_credentials")
    if not PASSWORD_CHECKS.acquire(blocking=False):
        raise HTTPException(429, "try_again_later")
    try:
        return _verify_student_code(code, payload)
    finally:
        PASSWORD_CHECKS.release()


def _verify_student_code(code, payload):
    now = _utcnow()
    with closing(db.conn()) as c, c:
        row = student_credentials.verify(c, code, payload.password, now)
        if not row or (row["temporary_until"] and row["temporary_until"] <= now.isoformat()):
            raise HTTPException(401, "invalid_student_credentials")
        if row["temporary_until"] and payload.new_password is None:
            return {"status": "password_change_required"}
        salt, digest = row["salt"], row["digest"]
        if payload.new_password is not None:
            if payload.new_password == payload.password or not payload.new_password.strip():
                raise HTTPException(422, "choose_a_different_password")
            salt, digest = student_credentials.password_record(payload.new_password)
        updated = c.execute(
            """UPDATE student_credentials SET salt=?,digest=?,temporary_until=NULL,failures=0,locked_until=NULL
               WHERE student_id=? AND digest=? AND (locked_until IS NULL OR locked_until<=?)
                 AND EXISTS (SELECT 1 FROM students WHERE id=? AND registered=1)""",
            (salt, digest, row["student_id"], row["digest"], now.isoformat(), row["student_id"]),
        )
        if updated.rowcount != 1:
            raise HTTPException(401, "invalid_student_credentials")
        if payload.new_password is not None:
            c.execute(
                """UPDATE mobile_sessions SET revoked_at=?
                   WHERE telegram_id=? AND independent=1 AND revoked_at IS NULL""",
                (now.isoformat(), row["telegram_id"]),
            )
            student_credentials.audit(c, row["student_id"], "password_changed", "student")
        return {"status": "authenticated", "role": "student",
                **_new_session(c, row["telegram_id"], independent=True)}


def _require_telegram(request: Request):
    if getattr(request.app.state, "student_code_only", False):
        raise HTTPException(status_code=503, detail="telegram_disabled")


@router.post("/auth/challenge", dependencies=[Depends(_require_telegram)])
def create_auth_challenge(payload: ChallengeRequest):
    challenge_id = secrets.token_hex(6)
    secret = secrets.token_hex(16)
    expires = (_utcnow() + timedelta(minutes=CHALLENGE_TTL_MINUTES)).isoformat()
    c = db.conn()
    c.execute(
        """INSERT INTO mobile_auth_challenges
           (challenge_id,secret_hash,status,expires_at,created_at)
           VALUES(?,?,'pending',?,?)""",
        (challenge_id, _hash(secret), expires, _utcnow().isoformat()),
    )
    c.commit()
    c.close()
    start_payload = f"mobile_{challenge_id}_{secret}"
    return {
        "challenge_id": challenge_id,
        "verification_url": f"https://t.me/{BOT_USERNAME}?start={start_payload}",
        "expires_in": CHALLENGE_TTL_MINUTES * 60,
        "poll_interval_seconds": 3,
    }


@router.post("/auth/challenge/{challenge_id}", dependencies=[Depends(_require_telegram)])
def poll_auth_challenge(challenge_id: str, payload: ChallengePollRequest):
    secret = payload.secret
    c = db.conn()
    row = c.execute(
        "SELECT * FROM mobile_auth_challenges WHERE challenge_id=?",
        (challenge_id,),
    ).fetchone()
    if not row or not secrets.compare_digest(row["secret_hash"], _hash(secret)):
        c.close()
        raise HTTPException(status_code=404, detail="challenge_not_found")
    # Expiration applies to approved but not yet consumed challenges too.
    # A late poll must never mint tokens after the five-minute window.
    if row["expires_at"] <= _utcnow().isoformat() and not row["consumed_at"]:
        c.execute(
            """UPDATE mobile_auth_challenges SET status='expired'
               WHERE challenge_id=? AND status IN ('pending','approved')
               AND consumed_at IS NULL""",
            (challenge_id,),
        )
        c.commit()
        c.close()
        return {"status": "expired"}
    if row["status"] != "approved":
        status = row["status"]
        c.close()
        return {"status": status}
    if row["consumed_at"]:
        c.close()
        return {"status": "consumed"}
    student = c.execute(
        "SELECT id FROM students WHERE telegram_id=? AND registered=1",
        (row["telegram_id"],),
    ).fetchone()
    if not student:
        c.close()
        raise HTTPException(status_code=403, detail="registered_student_required")
    consumed = c.execute(
        """UPDATE mobile_auth_challenges SET consumed_at=?
           WHERE challenge_id=? AND status='approved' AND consumed_at IS NULL AND expires_at>?""",
        (_utcnow().isoformat(), challenge_id, _utcnow().isoformat()),
    )
    if consumed.rowcount != 1:
        c.commit()
        c.close()
        return {"status": "consumed"}
    tokens = _new_session(c, int(row["telegram_id"]))
    c.commit()
    c.close()
    return {"status": "authenticated", "role": "student", **tokens}


def _authenticated_student(authorization: str | None):
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise HTTPException(status_code=401, detail="missing_access_token")
    c = db.conn()
    try:
        row = c.execute(
            """SELECT telegram_id FROM mobile_sessions
               WHERE access_token_hash=? AND revoked_at IS NULL
               AND access_expires_at>?""",
            (_hash(token), _utcnow().isoformat()),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=401, detail="invalid_or_expired_access_token")
        student = c.execute(
            """SELECT id,first_name,last_name,grade,track,city
               FROM students WHERE telegram_id=? AND registered=1""",
            (row["telegram_id"],),
        ).fetchone()
        if not student:
            raise HTTPException(status_code=401, detail="account_unavailable")
        return dict(student)
    finally:
        c.close()



class LiveResult(BaseModel):
    day: date
    ref: str = Field(default="", max_length=100, pattern=r"^(?:[ch]-[0-9]{1,16}-[0-9]{1,3}|p-[a-zA-Z0-9_-]+|)$")
    topic: str = Field(default="", max_length=100)
    minutes: int = Field(default=0, ge=0, le=1440)
    tests: int = Field(default=0, ge=0, le=1000)
    written: int = Field(default=0, ge=0, le=1000)
    answered: int = Field(default=0, ge=0, le=1000)


def _live_result(c, student_id, item):
    live = item.live
    if live is None:
        return ""
    if live.ref.startswith(("c-", "h-")):
        # Keep retries of offline events valid after a new plan is published.
        source, plan_id, index = live.ref.split("-")
        row = c.execute("SELECT content_json FROM plans WHERE student_id=? AND id=?",
                        (student_id, int(plan_id))).fetchone()
        valid = False
        if row:
            content = json.loads(row["content_json"])
            entries = content.get("schedule" if source == "c" else "tasks", [])
            if content.get("source") == "counselor" and int(index) < len(entries):
                block = entries[int(index)]
                if source == "c":
                    days = ("دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه", "یکشنبه")
                    valid = block[0] == days[live.day.weekday()] and block[3] == item.subject.strip()
                else:
                    valid = block["due"] == live.day.isoformat() and block["title"][:80] == item.subject.strip()
        if not valid:
            raise HTTPException(409, "plan_link_conflict")
    return live.model_dump_json()


class StudyActivityPayload(BaseModel):
    live: LiveResult | None = None
    event_id: str = Field(min_length=16, max_length=100, pattern=r"^[a-zA-Z0-9_-]+$")
    subject: str = Field(min_length=1, max_length=80)
    activity_type: str
    duration_minutes: int = Field(ge=1, le=720)
    test_count: int = Field(ge=0, le=1000)
    created_at: datetime


class StudySyncRequest(BaseModel):
    activities: list[StudyActivityPayload] = Field(min_length=1, max_length=50)


@router.post("/student/study-activities/sync")
def sync_study_activities(
    payload: StudySyncRequest,
    authorization: str | None = Header(default=None),
):
    """Idempotent, authenticated append-only sync. Never modify legacy reports."""
    student = _authenticated_student(authorization)
    student_id = int(student["id"])
    allowed = {"study", "practice", "review", "video"}
    for item in payload.activities:
        if item.activity_type not in allowed or not item.subject.strip():
            raise HTTPException(status_code=422, detail="invalid_activity")
        if item.created_at.tzinfo is None:
            raise HTTPException(status_code=422, detail="timezone_required")
    c = db.conn()
    try:
        accepted = []
        for item in payload.activities:
            live = _live_result(c, student_id, item)
            c.execute(
                """INSERT OR IGNORE INTO mobile_study_activities
                   (student_id,event_id,subject,activity_type,duration_minutes,
                    test_count,client_created_at,live_json)
                   VALUES(?,?,?,?,?,?,?,?)""",
                (student_id, item.event_id, item.subject.strip(), item.activity_type,
                 item.duration_minutes, item.test_count,
                 item.created_at.astimezone(timezone.utc).isoformat(), live),
            )
            existing = c.execute(
                """SELECT subject,activity_type,duration_minutes,test_count,client_created_at,live_json
                   FROM mobile_study_activities WHERE student_id=? AND event_id=?""",
                (student_id, item.event_id),
            ).fetchone()
            # A repeated event ID with different content is a conflict, not a success.
            if not existing or (
                existing["subject"] != item.subject.strip()
                or existing["activity_type"] != item.activity_type
                or existing["duration_minutes"] != item.duration_minutes
                or existing["test_count"] != item.test_count
                or existing["live_json"] != live
                or existing["client_created_at"] != item.created_at.astimezone(timezone.utc).isoformat()
            ):
                c.rollback()
                raise HTTPException(status_code=409, detail="event_id_conflict")
            accepted.append(item.event_id)
        c.commit()
        return {"accepted_event_ids": list(dict.fromkeys(accepted))}
    except Exception:
        c.rollback()
        raise
    finally:
        c.close()


class PersonalCell(BaseModel):
    model_config = {"extra": "forbid"}
    ref: str = Field(pattern=r"^p-[a-zA-Z0-9_-]{1,90}$")
    day: date
    subject: str = Field(min_length=1, max_length=100)
    topic: str = Field(default="", max_length=100)
    start: int | None = Field(default=None, ge=0, lt=1440)
    minutes: int = Field(ge=0, le=600)
    tests: int = Field(ge=0, le=1000)
    written: int = Field(ge=0, le=1000)
    checked: bool
    position: int | None = Field(default=None, ge=0, lt=100)


class PersonalPlan(BaseModel):
    model_config = {"extra": "forbid"}
    assignment_id: int = Field(gt=0, le=2**63-1)
    revision: int = Field(ge=0, le=2**63-2)
    cells: list[PersonalCell] = Field(max_length=3000)


@router.post("/student/personal-plan")
def sync_personal_plan(body: PersonalPlan, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    if len({x.ref for x in body.cells}) != len(body.cells):
        raise HTTPException(422, "duplicate_plan_ref")
    # Reports stay in the event store. Only academic targets and the manual
    # check are mirrored here, never a second copy of the student's results.
    cells = json.dumps([x.model_dump(mode="json") for x in body.cells], ensure_ascii=False)
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        current = c.execute("""SELECT a.id FROM student_counselor_assignments a
            JOIN counselors co ON a.counselor_id=co.id AND co.active=1
            WHERE a.student_id=? AND a.active=1 ORDER BY a.id DESC LIMIT 1""",
            (student["id"],)).fetchone()
        if not current or body.assignment_id != current["id"]:
            raise HTTPException(403, "inactive_assignment")
        old = c.execute("SELECT revision,cells FROM mobile_personal_plan WHERE assignment_id=?",
                        (body.assignment_id,)).fetchone()
        if old and old["cells"] == cells:
            return {"revision": old["revision"]}
        if body.revision != (old["revision"] if old else 0):
            raise HTTPException(409, "plan_revision_conflict")
        c.execute("""INSERT INTO mobile_personal_plan (assignment_id,revision,cells)
            VALUES(?,?,?) ON CONFLICT(assignment_id) DO UPDATE SET
            revision=excluded.revision,cells=excluded.cells""",
            (body.assignment_id, body.revision+1, cells))
        return {"revision": body.revision+1}


@router.get("/student/counselor")
def mobile_counselor(authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    return db.mobile_counselor_plan(student["id"])


class CoachingRequest(BaseModel):
    event_id: str = Field(min_length=16, max_length=100, pattern=r"^[a-zA-Z0-9_-]+$")
    assignment_id: int = Field(gt=0)
    topic: Literal["review", "plan"]


@router.post("/student/counselor/coaching-requests")
def request_coaching(payload: CoachingRequest, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    c = db.conn()
    try:
        c.execute("BEGIN IMMEDIATE")
        row = c.execute(
            """SELECT r.id FROM mobile_study_activities r
               JOIN student_counselor_assignments a ON a.student_id=r.student_id
               JOIN counselors co ON co.id=a.counselor_id
               WHERE r.student_id=? AND r.event_id=? AND a.id=? AND a.active=1 AND co.active=1""",
            (student["id"], payload.event_id, payload.assignment_id),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="activity_or_assignment_unavailable")
        c.execute(
            """INSERT INTO mobile_coaching_requests(activity_id, assignment_id, topic)
               VALUES(?,?,?) ON CONFLICT(activity_id, assignment_id) DO NOTHING""",
            (row["id"], payload.assignment_id, payload.topic),
        )
        saved = c.execute(
            """SELECT topic FROM mobile_coaching_requests WHERE activity_id=? AND assignment_id=?""",
            (row["id"], payload.assignment_id),
        ).fetchone()
        c.commit()
        return {"topic": saved["topic"]}
    finally:
        c.close()


@router.get("/student/counselor/messages")
def read_advisor_messages(authorization: str | None = Header(default=None),
                          before: int | None = Query(None, ge=1, le=2**63 - 1)):
    student = _authenticated_student(authorization)
    c = db.conn()
    try:
        c.execute("BEGIN")
        active = advisor_messages.assignment(c, student["id"])
        if active is None:
            return {"assignment_id": None, "messages": []}
        messages, cursor = advisor_messages.message_page(c, active["id"], before)
        return {"assignment_id": active["id"], "messages": messages,
                "next_before": cursor, "attachments": True}
    finally:
        c.close()


@router.post("/student/counselor/messages/{message_id}/read")
def acknowledge_advisor_message(message_id: int, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    if not advisor_messages.mark_read(student["id"], message_id):
        raise HTTPException(404, "message_unavailable")
    return {"read": True}


@router.get("/student/counselor/messages/{message_id}/audio")
def student_advisor_audio(message_id: int, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    audio = advisor_messages.read_audio(student["id"], message_id)
    if audio is None:
        raise HTTPException(404, "audio_unavailable")
    return Response(audio, media_type=advisor_messages.audio_mime(audio),
                    headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"})


@router.get("/student/counselor/messages/{message_id}/attachment")
def student_advisor_attachment(message_id: int, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    row = advisor_messages.read_attachment(student["id"], message_id)
    if row is None:
        raise HTTPException(404, "attachment_unavailable")
    name = advisor_messages.attachment_filename(row["media_type"])
    return Response(row["payload"], media_type="application/octet-stream", headers={
        "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
        "Content-Disposition": f'attachment; filename="{name}"',
    })


class AdvisorMessage(BaseModel):
    assignment_id: int = Field(gt=0)
    event_id: str = Field(pattern=r"^[a-f0-9]{32}$")
    text: str = Field(default="", max_length=1000)
    audio: str | None = Field(default=None, max_length=853392)
    attachment: str | None = Field(default=None, max_length=853392)


@router.post("/student/counselor/messages")
async def post_advisor_message(request: Request, authorization: str | None = Header(default=None)):
    student = await run_in_threadpool(_authenticated_student, authorization)
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > 864_000:
            raise HTTPException(413, "message_too_large")
        body.extend(chunk)
    try:
        payload = AdvisorMessage.model_validate_json(body)
        audio = None if payload.audio is None else base64.b64decode(payload.audio, validate=True)
        attachment = None if payload.attachment is None else base64.b64decode(payload.attachment, validate=True)
    except (ValidationError, binascii.Error, ValueError):
        raise HTTPException(422, "invalid_message")
    text = payload.text.strip()
    if ((audio is None and attachment is None and not text)
            or (audio is not None and (attachment is not None or not advisor_messages.valid_audio(audio)))
            or (attachment is not None and not advisor_messages.attachment_type(attachment))):
        raise HTTPException(422, "invalid_message")
    outcome, message_id = await run_in_threadpool(
        advisor_messages.save, student["id"], payload.assignment_id, payload.event_id, "student", text, audio, attachment=attachment,
    )
    if outcome != "saved":
        raise HTTPException({"unavailable": 404, "conflict": 409, "full": 429}[outcome], outcome)
    return {"event_id": payload.event_id, "message_id": message_id}


class EquationHelp(BaseModel):
    event_id: str = Field(pattern=r"^[a-f0-9]{32}$")
    assignment_id: int = Field(gt=0)
    question_id: Literal["balance-1", "balance-2", "balance-3",
                         "brackets-1", "brackets-2", "brackets-3", "balance-4", "brackets-4"]
    answer: int | None = Field(default=None, ge=-9999, le=9999)
    hint_count: int = Field(ge=0, le=2)
    mistake_count: int = Field(ge=0)


@router.post("/student/counselor/equation-help")
def send_equation_help(payload: EquationHelp, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    c = db.conn()
    try:
        c.execute("BEGIN IMMEDIATE")
        assignment = c.execute(
            """SELECT a.id FROM student_counselor_assignments a
               JOIN counselors co ON co.id=a.counselor_id
               WHERE a.id=? AND a.student_id=? AND a.active=1 AND co.active=1""",
            (payload.assignment_id, student["id"]),
        ).fetchone()
        if assignment is None:
            raise HTTPException(404, "assignment_not_available")
        details = (payload.question_id, payload.answer, payload.hint_count, payload.mistake_count)
        key = (payload.assignment_id, payload.event_id)
        c.execute(
            """INSERT INTO mobile_equation_help
               (assignment_id,event_id,question_id,answer,hint_count,mistake_count)
               VALUES(?,?,?,?,?,?) ON CONFLICT(assignment_id,event_id) DO NOTHING""",
            (*key, *details),
        )
        saved = c.execute(
            """SELECT question_id,answer,hint_count,mistake_count FROM mobile_equation_help
               WHERE assignment_id=? AND event_id=?""", key,
        ).fetchone()
        if tuple(saved) != details:
            raise HTTPException(409, "event_id_conflict")
        c.commit()
        return {"event_id": payload.event_id}
    finally:
        c.close()


@router.post("/student/counselor/plans/{plan_id}/tasks/{task_index}/complete")
def complete_plan_task(plan_id: int, task_index: int, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    if not db.complete_mobile_plan_task(student["id"], plan_id, task_index):
        raise HTTPException(404, "task_not_available")
    return {"plan_id": plan_id, "task_index": task_index, "completed": True}


@router.post("/student/counselor/plans/{plan_id}/receipt")
def receive_counselor_plan(plan_id: int, authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    received_at = db.acknowledge_mobile_plan(student["id"], plan_id)
    if received_at is None:
        raise HTTPException(status_code=404, detail="plan_not_available")
    return {"plan_id": plan_id, "received_at": received_at}


@router.get("/student/study-activities/feedback")
def student_report_feedback(authorization: str | None = Header(default=None),
                            day: str | None = Query(None, pattern=r"^\d{4}-\d{2}-\d{2}$"),
                            ref: str | None = Query(None, min_length=1, max_length=160)):
    student = _authenticated_student(authorization)
    if (day is None) != (ref is None):
        raise HTTPException(422, "incomplete_lesson_reference")
    return {"feedback": db.mobile_report_feedback(student["id"], day, ref)}


@router.get("/student/study-plan")
def mobile_study_plan(authorization: str | None = Header(default=None)):
    student = _authenticated_student(authorization)
    c = db.conn()
    try:
        row = c.execute(
            """SELECT id,title,created_at,content_json FROM plans
               WHERE student_id=? AND status='active'
                 AND CASE WHEN json_valid(content_json) THEN
                       CASE WHEN json_extract(content_json,'$.source')='counselor' THEN EXISTS (
                     SELECT 1 FROM student_counselor_assignments a
                     JOIN counselors co ON co.id=a.counselor_id
                     WHERE a.student_id=plans.student_id AND a.active=1 AND co.active=1
                       AND a.id=json_extract(plans.content_json,'$.assignment_id')
                 ) ELSE 1 END ELSE 1 END
               ORDER BY id DESC LIMIT 1""",
            (student["id"],),
        ).fetchone()
    finally:
        c.close()
    if row is None:
        return {"plan": None}
    content = json.loads(row["content_json"] or "{}")
    return {"plan": {
        "id": row["id"],
        "title": row["title"],
        "created_at": row["created_at"],
        "schedule": content.get("schedule", []),
    }}


@router.get("/student/profile")
def mobile_student_profile(authorization: str | None = Header(default=None)):
    """Return only the authenticated student's minimal profile; no contact details."""
    student = _authenticated_student(authorization)
    return {
        "student_id": student["id"],
        "first_name": student["first_name"],
        "last_name": student["last_name"],
        "grade": student["grade"],
        "track": student["track"],
        "city": student["city"],
    }


@router.get("/auth/me")
def mobile_identity(authorization: str | None = Header(default=None)):
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise HTTPException(status_code=401, detail="missing_access_token")
    c = db.conn()
    row = c.execute(
        """SELECT telegram_id,access_expires_at FROM mobile_sessions
           WHERE access_token_hash=? AND revoked_at IS NULL""",
        (_hash(token),),
    ).fetchone()
    if not row or row["access_expires_at"] <= _utcnow().isoformat():
        c.close()
        raise HTTPException(status_code=401, detail="invalid_or_expired_access_token")
    student = c.execute(
        "SELECT id FROM students WHERE telegram_id=? AND registered=1",
        (row["telegram_id"],),
    ).fetchone()
    c.close()
    if not student:
        raise HTTPException(status_code=401, detail="account_unavailable")
    return {"authenticated": True, "role": "student"}


@router.post("/auth/refresh")
def refresh_session(payload: RefreshRequest):
    token_hash = _hash(payload.refresh_token)
    c = db.conn()
    row = c.execute(
        """SELECT * FROM mobile_sessions
           WHERE refresh_token_hash=? AND revoked_at IS NULL""",
        (token_hash,),
    ).fetchone()
    if not row or row["refresh_expires_at"] <= _utcnow().isoformat():
        c.close()
        raise HTTPException(status_code=401, detail="invalid_refresh_token")
    student = c.execute(
        "SELECT id FROM students WHERE telegram_id=? AND registered=1",
        (row["telegram_id"],),
    ).fetchone()
    if not student:
        c.execute("UPDATE mobile_sessions SET revoked_at=? WHERE id=?",
                  (_utcnow().isoformat(), row["id"]))
        c.commit()
        c.close()
        raise HTTPException(status_code=401, detail="account_unavailable")
    # Rotate the refresh token atomically. If another request already used it,
    # do not create a second session from the same token.
    revoked = c.execute(
        """UPDATE mobile_sessions SET revoked_at=?
           WHERE id=? AND refresh_token_hash=? AND revoked_at IS NULL""",
        (_utcnow().isoformat(), row["id"], token_hash),
    )
    if revoked.rowcount != 1:
        c.close()
        raise HTTPException(status_code=401, detail="invalid_refresh_token")
    tokens = _new_session(
        c, int(row["telegram_id"]), independent="independent" in row.keys() and bool(row["independent"]),
    )
    c.commit()
    c.close()
    return {"role": "student", **tokens}


@router.post("/auth/logout")
def logout_session(payload: LogoutRequest, authorization: str | None = Header(default=None)):
    """Revoke the current session, requiring both its access and refresh credentials."""
    scheme, _, access_token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not access_token:
        raise HTTPException(status_code=401, detail="missing_access_token")
    c = db.conn()
    try:
        session = c.execute(
            """SELECT id FROM mobile_sessions
               WHERE access_token_hash=? AND refresh_token_hash=?
               AND revoked_at IS NULL""",
            (_hash(access_token), _hash(payload.refresh_token)),
        ).fetchone()
        if not session:
            raise HTTPException(status_code=401, detail="invalid_session")
        c.execute(
            "UPDATE mobile_sessions SET revoked_at=? WHERE id=? AND revoked_at IS NULL",
            (_utcnow().isoformat(), session["id"]),
        )
        c.commit()
        return {"logged_out": True}
    finally:
        c.close()


def approve_mobile_challenge(challenge_id: str, secret: str, telegram_id: int) -> bool:
    """Approve a valid challenge only for an existing registered student."""
    student = db.get_student_by_tg(int(telegram_id))
    if not student or not student["registered"]:
        return False
    c = db.conn()
    row = c.execute(
        """SELECT secret_hash FROM mobile_auth_challenges
           WHERE challenge_id=? AND status='pending' AND expires_at>?""",
        (challenge_id, _utcnow().isoformat()),
    ).fetchone()
    if not row or not secrets.compare_digest(row["secret_hash"], _hash(secret)):
        c.close()
        return False
    cur = c.execute(
        """UPDATE mobile_auth_challenges
           SET status='approved',telegram_id=?,approved_at=?
           WHERE challenge_id=? AND status='pending' AND expires_at>?""",
        (int(telegram_id), _utcnow().isoformat(), challenge_id, _utcnow().isoformat()),
    )
    c.commit()
    ok = cur.rowcount == 1
    c.close()
    return ok
