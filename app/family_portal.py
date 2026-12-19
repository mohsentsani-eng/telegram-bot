"""Time-limited, consent-gated family summaries on the independent center only."""
from contextlib import closing
from datetime import datetime, timedelta
from hashlib import sha256
from html import escape
import secrets
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Form, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse

from . import db
from .admin import guard, _check_student_account_token, page
from .counselor_portal import PLAN_DAYS, _active_lesson, _week_results

router = APIRouter()
LIVE_ACCESS = """
    SELECT a.id, a.student_id, s.grade, s.track
      FROM family_report_access f
      JOIN students s ON s.id=f.student_id AND s.registered=1
      JOIN student_counselor_assignments a
        ON a.id=f.assignment_id AND a.student_id=s.id AND a.active=1
      JOIN counselors co ON co.id=a.counselor_id AND co.active=1
     WHERE f.expires_at > unixepoch()
"""


def _fa(value):
    return str(value).translate(str.maketrans("0123456789", "۰۱۲۳۴۵۶۷۸۹"))


def _digest(value):
    return sha256(value.encode()).hexdigest()


def _audit(c, student_id, actor, action):
    c.execute("""INSERT INTO audit_logs(actor_type,action,entity_type,entity_id)
                 VALUES (?,?,'student',?)""", (actor, action, str(student_id)))


def grant_form(student_id, csrf):
    return f"""<details class="card"><summary>گزارش محدود خانواده</summary>
    <p>فقط برای ولی احراز‌شده با مجوز اشتراک آمار امروز و هفته و توصیهٔ خانوادگی.
    صدور مجدد، دسترسی قبلی را لغو می‌کند.</p>
    <form method="post" action="/admin/student/{student_id}/family-access">
    <input type="hidden" name="csrf" value="{escape(csrf)}">
    <label><input style="width:auto" type="checkbox" name="consent" value="verified">
    هویت ولی و مجوز اشتراک این گزارش بررسی و ثبت شده‌اند.</label>
    <button name="action" value="grant">صدور کد یک‌بارمصرف</button>
    <button name="action" value="revoke">لغو دسترسی</button></form></details>"""


@router.post("/admin/student/{student_id}/family-access", response_class=HTMLResponse)
def change_access(request: Request, student_id: int, csrf: str = Form(...),
                  action: str = Form(...), consent: str = Form("")):
    if (redirect := guard(request)):
        return redirect
    _check_student_account_token(request, csrf)
    back = f"/admin/student/{student_id}/reports"
    with closing(db.conn()) as c, c:
        if action == "revoke":
            c.execute("DELETE FROM family_report_access WHERE student_id=?", (student_id,))
            _audit(c, student_id, "admin", "family_revoked")
            return RedirectResponse(back, 303)
        if action != "grant" or consent != "verified":
            raise HTTPException(403, "تأیید هویت ولی و مجوز اشتراک لازم است.")
        code = secrets.token_urlsafe(18)
        changed = c.execute("""INSERT INTO family_report_access
                    (student_id,assignment_id,invite_hash,expires_at)
                SELECT s.id,a.id,?,unixepoch()+600
                FROM students s JOIN student_counselor_assignments a ON a.student_id=s.id
                JOIN counselors co ON co.id=a.counselor_id AND co.active=1
                WHERE s.id=? AND s.registered=1 AND a.active=1 ORDER BY a.id DESC LIMIT 1
                ON CONFLICT(student_id) DO UPDATE SET assignment_id=excluded.assignment_id,
                  invite_hash=excluded.invite_hash,session_hash=NULL,expires_at=excluded.expires_at""",
                (_digest(code), student_id))
        if not changed.rowcount:
            raise HTTPException(409, "پرونده و تخصیص فعال لازم است.")
        _audit(c, student_id, "admin", "family_permission_verified")
    return page("گزارش خانواده", f"""<h2>ورود خانواده</h2><p>نشانی ورود <bdi>/family/login</bdi></p>
         <p>کد یک‌بارمصرف را فقط به ولی احراز‌شده تحویل دهید. اعتبار ورود ۱۰ دقیقه است.</p>
         <bdi>{code}</bdi><p><a href="{back}">بازگشت به پرونده</a></p>""")


def _screen(content, status=200):
    return HTMLResponse("""<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>خانواده | Apex360</title>
    <style>body{background:#f0f8fc;color:#163651;font:16px/1.9 Tahoma,sans-serif;margin:0}
    main{max-width:34rem;margin:5vh auto;padding:18px}article{background:white;border-radius:20px;
    padding:18px;margin:12px 0;overflow-wrap:anywhere}h1{font-size:1.35rem}
    h2{color:#00685e;font-size:1.1rem}button,input{font:inherit;border:1px solid #85b5c5;
    border-radius:12px;padding:8px;width:100%;box-sizing:border-box;margin:8px 0}
    button{background:#095bbd;color:white;cursor:pointer}</style>
    <main><strong>Apex360 · ترنم همدلی</strong>""" + content + "</main></html>", status_code=status)


@router.get("/family/login")
def login_form():
    return _screen("""<article><h1>گزارش خانواده</h1>
        <form action="/family/login" method="post"><label>کد یک‌بارمصرف مرکز
        <input name="code" dir="ltr" autocomplete="one-time-code" type="password" maxlength="64" required>
        </label><button>دیدن گزارش</button></form></article>""")


@router.post("/family/login")
def login(request: Request, code: str = Form(..., max_length=64)):
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        row = c.execute(LIVE_ACCESS + " AND f.invite_hash=?", (_digest(code.strip()),)).fetchone()
        if not row:
            return _screen('<article>کد نامعتبر یا منقضی شده است. <a href="/family/login">ورود دوباره</a></article>', 401)
        token = secrets.token_urlsafe(32)
        c.execute("""UPDATE family_report_access SET invite_hash=NULL,session_hash=?,
                     expires_at=unixepoch()+900 WHERE student_id=?""", (_digest(token), row["student_id"]))
        _audit(c, row["student_id"], "family", "family_signed_in")
    request.session.clear()
    request.session["family"] = token
    return RedirectResponse("/family", 303)


@router.post("/family/logout")
def logout(request: Request):
    token = request.session.pop("family", None)
    if token:
        with closing(db.conn()) as c, c:
            c.execute("DELETE FROM family_report_access WHERE session_hash=?", (_digest(token),))
    return RedirectResponse("/family/login", 303)


@router.get("/family")
def report(request: Request):
    token = request.session.get("family")
    if not token:
        return RedirectResponse("/family/login", 303)
    today = datetime.now(ZoneInfo("Asia/Tehran")).date()
    saturday = today - timedelta(days=(today.weekday()+2) % 7)
    with closing(db.conn()) as c:
        c.execute("BEGIN")
        row = c.execute(LIVE_ACCESS + " AND f.session_hash=?", (_digest(token),)).fetchone()
        if not row:
            request.session.pop("family", None)
            return RedirectResponse("/family/login", 303)
        sid = row["student_id"]
        totals = db.mobile_summary(c, sid)
        data = db.mobile_counselor_plan(sid)
        if (data["assignment"] or {}).get("id") != row["id"]:
            raise HTTPException(403)
        results = {(r["ref"], r["day"]): r["minutes"] for r in _week_results(c, sid, saturday)}
    # Render only the agreed aggregates and explicitly shareable advice. Never
    # pass profiles, task titles, report text, notes or messages to the browser.
    cards = []
    for period, label in (("today", "امروز"), ("calendar", "از شنبه تا امروز")):
        minutes = totals[f"{period}_minutes"] if totals else 0
        tests = totals[f"{period}_tests"] if totals else 0
        summary = (f"{_fa(minutes)} دقیقه مطالعه · {_fa(tests)} تست" if minutes
                   else "گزارشی از اپ نرسیده است.")
        cards.append(f"<article><h2>{label}</h2>{summary}</article>")
    plan = data["plan"]
    if plan and plan["from_week"] <= saturday.isoformat():
        goal = earned = 0
        for index, block in enumerate(plan["schedule"]):
            day, start, end, subject = block[:4]
            if day not in PLAN_DAYS:
                continue
            when = saturday + timedelta(days=PLAN_DAYS.index(day))
            if when <= today and _active_lesson(row, subject, when.isoformat()):
                goal += end - start
                earned += min(end-start, results.get((f"c-{plan['id']}-{index}", when.isoformat()), 0))
        if goal:
            cards.append(f"<article><h2>نوبت‌های زمان‌دار مشاور از شنبه تا امروز</h2>{_fa(earned)} از {_fa(goal)} دقیقه تا سقف هر تکلیف</article>")
        if plan.get("family_advice"):
            cards.append(f"<article><h2>پیشنهاد مشاور برای خانواده</h2>{escape(plan['family_advice'])}</article>")
    return _screen("<h1>گزارش خانواده</h1>" + "".join(cards) +
                   """<small>فقط عملکرد همگام‌شدهٔ اپ به وقت تهران. آمار مطالعه شامل گزارش دستی
                   و زمان‌سنج است. ممکن است گزارش‌های آفلاین هنوز نرسیده باشند.</small>
                   <form method="post" action="/family/logout"><button>خروج</button></form>""")
