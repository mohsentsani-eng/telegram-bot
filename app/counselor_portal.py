import json
from pathlib import Path
import hashlib
import hmac
import html
import secrets
import re
from contextlib import closing
from datetime import date, datetime, timezone, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Request, Form, HTTPException, Query
from starlette.concurrency import run_in_threadpool
from starlette.datastructures import UploadFile

from fastapi.responses import HTMLResponse, RedirectResponse, Response
from . import advisor_messages, db

router = APIRouter()
ITERATIONS = 310000
PLAN_DAYS = ("شنبه", "یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه")
PLAN_DIGITS = str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")
COACHING_TOPICS = {"review": "مرور", "plan": "تنظیم برنامه"}

def _esc(value):
    return html.escape(str(value or ""))

def _hash_password(password, salt=None):
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), ITERATIONS).hex()
    return f"pbkdf2_sha256\u0024{ITERATIONS}\u0024{salt}\u0024{digest}"

def _verify_password(password, stored):
    try:
        scheme, iterations, salt, expected = stored.split("$", 3)
        if scheme != "pbkdf2_sha256": return False
        actual = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), int(iterations)).hex()
        return hmac.compare_digest(actual, expected)
    except (ValueError, TypeError):
        return False

def _counselor(req):
    cid = req.session.get("counselor_id")
    if not cid or not req.session.get("counselor_auth"): return None
    c = db.conn()
    row = c.execute("""SELECT co.id,co.name,co.telegram_id,co.active,ca.username
        FROM counselors co JOIN counselor_accounts ca ON ca.counselor_id=co.id
        WHERE co.id=? AND co.active=1 AND ca.active=1""", (int(cid),)).fetchone()
    c.close()
    return row

def _guard(req):
    return _counselor(req)

def _page(title, body, counselor=None):
    who = f"<p class='muted'>ورود: {_esc(counselor['name'])}</p>" if counselor else ""
    return HTMLResponse(f"""<!doctype html><html lang="fa" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow,noarchive">
<title>{_esc(title)} | پنل مشاور ترنم همدلی</title>
<style>
body{{font-family:Tahoma,Arial,sans-serif;max-width:1100px;margin:24px auto;padding:0 14px;background:#f5f7fb;color:#1f2937;line-height:1.9}}
header,.card{{background:white;border:1px solid #e5e7eb;border-radius:14px;padding:16px;margin:12px 0}}
nav{{display:flex;gap:8px;flex-wrap:wrap}}nav a,.btn,button{{background:#1557b0;color:white;text-decoration:none;padding:8px 13px;border:0;border-radius:8px;font-family:inherit;cursor:pointer}}
input,textarea,select{{box-sizing:border-box;width:100%;padding:10px;margin:5px 0 12px;border:1px solid #cbd5e1;border-radius:8px;font-family:inherit}}
textarea{{min-height:90px}}table{{width:100%;border-collapse:collapse;background:white}}th,td{{padding:9px;border-bottom:1px solid #e5e7eb;text-align:right;vertical-align:top;font-size:13px}}
.grid{{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}}.muted{{color:#64748b;font-size:13px}}.warn{{background:#fff7ed;padding:12px;border-radius:10px}}.ok{{background:#ecfdf3;padding:12px;border-radius:10px}}
@media screen and (max-width:760px){{
 body{{margin:12px auto;padding:0 10px;overflow-wrap:anywhere}}
 h1{{font-size:21px}}h2{{font-size:18px}}
 body>table,.card>table{{display:block;overflow-x:auto}}
 th,td{{min-width:76px}}audio{{max-width:100%}}
}}
</style></head><body><header><h1>پنل اختصاصی مشاوران ترنم همدلی</h1>{who}
<nav><a href="/counselor">داشبورد</a><a href="/counselor/logout">خروج امن</a></nav></header>{body}</body></html>""", media_type="text/html; charset=utf-8")

@router.get("/counselor/login", response_class=HTMLResponse)
def login_page(req: Request):
    if _counselor(req): return RedirectResponse("/counselor", status_code=303)
    return HTMLResponse("""<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow,noarchive"><title>ورود مشاور</title>
<body style="font-family:Tahoma;max-width:420px;margin:70px auto;background:#f5f7fb;padding:20px;line-height:2">
<h2>ورود مشاور ترنم همدلی</h2><form method="post"><label>نام کاربری</label><input name="username" required autocomplete="username">
<label>رمز عبور</label><input type="password" name="password" required autocomplete="current-password">
<button style="padding:10px 18px;background:#1557b0;color:white;border:0;border-radius:8px">ورود</button></form></body></html>""", media_type="text/html; charset=utf-8")

@router.post("/counselor/login")
def login(req: Request, username: str = Form(...), password: str = Form(...)):
    c = db.conn()
    row = c.execute("""SELECT ca.counselor_id,ca.password_hash FROM counselor_accounts ca
        JOIN counselors co ON co.id=ca.counselor_id
        WHERE ca.username=? AND ca.active=1 AND co.active=1""", (username.strip(),)).fetchone()
    c.close()
    if row and _verify_password(password, row["password_hash"]):
        req.session.clear()
        req.session["counselor_auth"] = True
        req.session["counselor_id"] = int(row["counselor_id"])
        return RedirectResponse("/counselor", status_code=303)
    return HTMLResponse("<meta charset='utf-8'><p dir='rtl'>نام کاربری یا رمز عبور نادرست است. <a href='/counselor/login'>تلاش دوباره</a></p>", status_code=401)

@router.get("/counselor/logout")
def logout(req: Request):
    req.session.pop("counselor_auth", None)
    req.session.pop("counselor_id", None)
    return RedirectResponse("/counselor/login", status_code=303)

@router.get("/counselor", response_class=HTMLResponse)
def dashboard(req: Request, missing_reports: bool = False):
    co = _guard(req)
    if not co: return RedirectResponse("/counselor/login", status_code=303)
    c = db.conn()
    students = c.execute(f"""WITH week AS ({db.MOBILE_WEEK_SQL})
        SELECT week.reports,week.minutes,week.calendar_minutes,week.prior_days,week.study_days,week.prior_minutes,s.id,s.first_name,s.last_name,s.grade,s.track,
        (SELECT MAX(report_date) FROM daily_reports dr WHERE dr.student_id=s.id) last_report,
        (SELECT COUNT(*) FROM followups f WHERE f.student_id=s.id AND f.status='open') open_followups
        FROM students s JOIN student_counselor_assignments a ON a.student_id=s.id AND a.active=1
        LEFT JOIN week ON week.student_id=s.id
        WHERE a.counselor_id=? AND (?=0 OR COALESCE(week.reports,0)=0) ORDER BY s.first_name,s.last_name""", (co["id"],missing_reports)).fetchall()
    flags = c.execute("""SELECT f.id,f.severity,f.reason,f.created_at,s.id student_id,s.first_name,s.last_name
        FROM ai_flags f JOIN students s ON s.id=f.student_id
        JOIN student_counselor_assignments a ON a.student_id=s.id AND a.active=1 AND a.counselor_id=?
        WHERE f.status='open' ORDER BY CASE f.severity WHEN 'urgent_review' THEN 1 WHEN 'followup' THEN 2 ELSE 3 END,f.id DESC LIMIT 50""", (co["id"],)).fetchall()
    requests = c.execute(
        """SELECT s.id student_id,s.first_name,s.last_name,r.subject,q.topic,q.created_at
           FROM student_counselor_assignments a
           JOIN students s ON s.id=a.student_id
           JOIN mobile_coaching_requests q ON q.assignment_id=a.id
           JOIN mobile_study_activities r ON r.id=q.activity_id AND r.student_id=s.id
           LEFT JOIN mobile_report_feedback f ON f.activity_id=r.id AND f.assignment_id=a.id
           WHERE a.active=1 AND a.counselor_id=? AND f.activity_id IS NULL
           ORDER BY q.created_at,r.id LIMIT 50""", (co["id"],),
    ).fetchall()
    unanswered = c.execute(
        """SELECT s.id student_id,s.first_name,s.last_name,m.id,m.text,m.created_at,
                  m.audio IS NOT NULL has_audio
           FROM student_counselor_assignments a JOIN students s ON s.id=a.student_id
           JOIN mobile_advisor_messages m ON m.assignment_id=a.id AND m.author='student'
           WHERE a.active=1 AND a.counselor_id=? AND NOT EXISTS (
               SELECT 1 FROM mobile_advisor_messages r WHERE r.assignment_id=a.id
               AND r.author='counselor' AND r.reply_to=m.id)
           ORDER BY m.id LIMIT 50""", (co["id"],),
    ).fetchall()
    c.close()
    queue = "".join(
        f"<tr><td><a href='/counselor/student/{r['student_id']}#apex-reports'>"
        f"{_esc(r['first_name'])} {_esc(r['last_name'])}</a></td><td>{_esc(r['subject'])}</td>"
        f"<td>{_esc(COACHING_TOPICS.get(r['topic']))}</td><td>{_esc(r['created_at'])}</td></tr>"
        for r in requests
    )
    inbox = "".join(
        f"<tr><td><a href='/counselor/student/{m['student_id']}?before={m['id'] + 1}#message-{m['id']}'>"
        f"{_esc(m['first_name'])} {_esc(m['last_name'])}</a></td>"
        f"<td>{_esc(m['text'][:100]) or ('پیام صوتی' if m['has_audio'] else 'پیوست')}</td>"
        f"<td>{_esc(m['created_at'])}</td></tr>" for m in unanswered
    )
    trs = "".join(
        f"<tr><td><a href='/counselor/student/{r['id']}'>{_esc(r['first_name'])} {_esc(r['last_name'])}</a></td>"
        f"<td>{_esc(r['grade'])}</td><td>{_esc(r['track'])}</td>"
        f"<td>{_esc(r['last_report'] or '—')}</td>"
        f"<td>{r['calendar_minutes'] or 0} دقیقه از شنبه</td>"
        f"<td>{r['reports'] or 0} گزارش · {r['minutes'] or 0} دقیقه</td>"
        f"<td>{_esc(db.mobile_followup_reason(r)) or '—'}</td><td>{r['open_followups']}</td></tr>"
        for r in students
    )
    frows = "".join(f"<tr><td><a href='/counselor/student/{r['student_id']}'>{_esc(r['first_name'])} {_esc(r['last_name'])}</a></td><td>{_esc(r['severity'])}</td><td>{_esc(r['reason'])}</td><td>{_esc(r['created_at'])}</td></tr>" for r in flags)
    body = f"""<h2>داشبورد من</h2><p><a href="/counselor">همه دانش‌آموزان</a> · <a href="/counselor?missing_reports=true">بدون گزارش اپ در هفت روز اخیر</a></p><div class="grid"><div class="card">دانش‌آموزان تخصیص‌یافته<h2>{len(students)}</h2></div><div class="card">موارد نیازمند بررسی<h2>{len(flags)}</h2></div></div>
<p class="muted">فقط دانش‌آموزان شما و گزارش‌های همگام‌شدهٔ اپ در مقایسه آمده‌اند. پیش از پیگیری، وضعیت اتصال را بررسی کنید.</p>
<h2>پیام‌های در انتظار پاسخ</h2>
<table><tr><th>دانش‌آموز</th><th>پیام</th><th>زمان (UTC)</th></tr>{inbox or '<tr><td colspan="3">پیام بی‌پاسخی وجود ندارد.</td></tr>'}</table>
<h2>درخواست‌های بی‌پاسخ Apex360</h2>
<table><tr><th>دانش‌آموز</th><th>درس</th><th>درخواست</th><th>زمان (UTC)</th></tr>{queue or '<tr><td colspan="4">درخواست بی‌پاسخی وجود ندارد.</td></tr>'}</table>
<h2>پرونده دانش‌آموزان</h2><table><tr><th>نام</th><th>پایه</th><th>رشته</th><th>آخرین گزارش روزانهٔ بات</th><th>از شنبه تا امروز (تهران)</th><th>هفت روز اخیر اپ (تهران)</th><th>مقایسه با هفت روز قبل</th><th>پیگیری باز</th></tr>{trs or '<tr><td colspan="8">هنوز دانش‌آموزی به شما تخصیص داده نشده است.</td></tr>'}</table>
<h2>موارد نیازمند بررسی</h2><table><tr><th>دانش‌آموز</th><th>اولویت</th><th>خلاصه</th><th>تاریخ</th></tr>{frows or '<tr><td colspan="4">مورد بازی ثبت نشده است.</td></tr>'}</table>
<div class="warn">جزئیات حساس دانش‌آموز در پیام تلگرام ارسال نمی‌شود؛ اطلاعات پرونده فقط در پنل امن دیده می‌شود.</div>"""
    return _page("داشبورد مشاور", body, co)

def _active_lesson(student, lesson, day):
    # Filter the display only. Do not renumber immutable schedule references.
    today = datetime.now(ZoneInfo("Asia/Tehran")).date()
    if day and day < (today - timedelta(days=(today.weekday()+2)%7)).isoformat():
        return True
    grade = re.sub(r"^پایه\s*", "", (student["grade"] or "").translate(PLAN_DIGITS).strip()).split(" ")[0]
    grades = ("اول", "دوم", "سوم", "چهارم", "پنجم", "ششم", "هفتم", "هشتم", "نهم", "دهم", "یازدهم", "دوازدهم")
    level = grades.index(grade) + 1 if grade in grades else int(grade) if re.fullmatch(r"[1-9]|1[0-2]", grade) else 0
    if not level:
        return True
    def clean(name):
        return re.sub(r"[\s‌ـ\u064B-\u065F\u200E\u200F]", "", name.replace("ي","ی").replace("ك","ک"))
    lesson = re.sub(r"^(?:درس|مرور|مطالعهٔ?)\s+", "", lesson.strip())
    title = re.split(r"[·:،|–—(؛\-/]|\s+(?:فصل|درس|مبحث|پایه)\s+", lesson)[0]
    key = re.sub(r"(?:[۰-۹0-9٠-٩]+|هفتم|هشتم|نهم|دهم|یازدهم|دوازدهم)$","",clean(title))
    if level >= 10 and key in {"علوم","علومعمومی","علومتجربی","مطالعاتاجتماعی","اجتماعی","مطالعات","علومپایه","پیامهایآسمان","کاروفناوری","هدیههایآسمان"}:
        return False
    if level >= 10 and re.match(r"^(?:مطالعاتاجتماعی|اجتماعی|علومعمومی)(?:هفتم|هشتم|نهم|دهم|یازدهم|دوازدهم|متوسطه|تست|صفحه|پایه|فصل|درس)", key):
        return False
    track = clean(student["track"] or "")
    key = {"زیست":"زیستشناسی","گسسته":"ریاضیاتگسسته","فنونادبی":"علوموفنونادبی"}.get(key,key)
    if level < 10:
        return key not in {"زیستشناسی","فیزیک","شیمی","حسابان","هندسه","زمینشناسی","آمارواحتمال",
                           "ریاضیاتگسسته","جامعهشناسی","ریاضیوآمار","منطق","فلسفه","علوموفنونادبی",
                           "روانشناسی","اقتصاد","جغرافیایایران"}
    if level==10 and key in {"حسابان","آمارواحتمال","ریاضیاتگسسته","زمینشناسی","فلسفه","روانشناسی"}:
        return False
    if not any(t in track for t in ("تجربی","ریاضی","انسانی","معارف")):
        return True
    if key in ("زیستشناسی","زمینشناسی"):
        return "تجربی" in track and (key!="زمینشناسی" or level==11)
    if key in ("هندسه","حسابان","آمارواحتمال","ریاضیاتگسسته"):
        return "ریاضی" in track and (key!="آمارواحتمال" or level==11) and (key!="ریاضیاتگسسته" or level==12)
    if key in ("فیزیک","شیمی"):
        return "ریاضی" in track or "تجربی" in track
    if key in ("جامعهشناسی","ریاضیوآمار","منطق","اقتصاد","فلسفه","روانشناسی","علوموفنونادبی"):
        return ("انسانی" in track or "معارف" in track) and (key not in ("منطق","اقتصاد") or level==10) and (key!="روانشناسی" or level==11)
    return key!="جغرافیایایران" or level==10


def _week_results(c, student_id, saturday):
    return c.execute("""
        SELECT json_extract(live_json, '$.ref') ref,json_extract(live_json, '$.day') day,
               SUM(duration_minutes) minutes,SUM(test_count) tests,
               SUM(json_extract(live_json, '$.answered')) answered
        FROM mobile_study_activities WHERE student_id=? AND live_json!=''
        AND json_extract(live_json, '$.day') BETWEEN ? AND ? GROUP BY ref,day""",
        (student_id, saturday.isoformat(), (saturday + timedelta(days=6)).isoformat())).fetchall()


@router.get("/counselor/student/{student_id}/week-status")
def week_status(req: Request, student_id: int, saturday: date, assignment: int, response: Response):
    co = _guard(req)
    if not co or not 1900 <= saturday.year <= 2200 or saturday.weekday() != 5:
        raise HTTPException(403)
    response.headers["Cache-Control"] = "no-store"
    with closing(db.conn()) as c:
        c.execute("BEGIN")
        row = c.execute("""SELECT p.cells,s.grade,s.track FROM student_counselor_assignments a JOIN students s ON s.id=a.student_id
            JOIN counselors co ON a.counselor_id=co.id AND co.active=1
            LEFT JOIN mobile_personal_plan p ON p.assignment_id=a.id
            WHERE a.student_id=? AND a.counselor_id=? AND a.active=1 AND a.id=?""",
            (student_id, co["id"], assignment)).fetchone()
        if not row:
            raise HTTPException(403)
        results = _week_results(c, student_id, saturday)
        days = [(saturday + timedelta(days=i)).isoformat() for i in range(7)]
        personal = [cell for cell in json.loads(row["cells"] or "[]") if cell["day"] in days and _active_lesson(row,cell["subject"],cell["day"])]
        return {"personal":personal,"results":[dict(r) for r in results if r["ref"]]}


@router.get("/counselor/student/{student_id}", response_class=HTMLResponse)
def student_page(req: Request, student_id: int, live_week: date | None = None, before: int | None = Query(None, ge=1, le=2**63 - 1)):
    co = _guard(req)
    if not co: return RedirectResponse("/counselor/login", status_code=303)
    c = db.conn()
    c.execute("BEGIN")
    s = c.execute("""SELECT s.*,a.id assignment_id FROM students s JOIN student_counselor_assignments a
        ON a.student_id=s.id AND a.active=1 AND a.counselor_id=? WHERE s.id=?""", (co["id"], student_id)).fetchone()
    if not s:
        c.close()
        return _page("دسترسی مجاز نیست", "<div class='warn'>این پرونده به شما تخصیص فعال ندارد.</div>", co)
    reports = c.execute("""SELECT dr.*,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='mood') mood,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='stress') stress,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='motivation') motivation
        FROM daily_reports dr WHERE dr.student_id=? ORDER BY dr.report_date DESC LIMIT 45""", (student_id,)).fetchall()
    selected = live_week or datetime.now(ZoneInfo("Asia/Tehran")).date()
    if not 1900 <= selected.year <= 2200:
        raise HTTPException(422, "invalid_week")
    saturday = selected - timedelta(days=(selected.weekday()+2) % 7)
    week_results = _week_results(c, student_id, saturday)
    mobile_reports = c.execute(
        """SELECT r.event_id,r.subject,r.activity_type,r.duration_minutes,r.test_count,
                  r.client_created_at,r.live_json,f.message,q.topic
           FROM mobile_study_activities r
           JOIN student_counselor_assignments a
             ON a.student_id=r.student_id AND a.active=1 AND a.counselor_id=?
           LEFT JOIN mobile_report_feedback f ON f.activity_id=r.id AND f.assignment_id=a.id
           LEFT JOIN mobile_coaching_requests q ON q.activity_id=r.id AND q.assignment_id=a.id
           WHERE r.student_id=?
           ORDER BY (q.topic IS NOT NULL AND f.message IS NULL) DESC,
                    r.client_created_at DESC,r.id DESC LIMIT 45""", (co["id"], student_id),
    ).fetchall()
    summary = db.mobile_summary(c, student_id)
    followup_hint = db.mobile_followup_reason(summary)
    if summary is None:
        summary = dict(reports=0, study_days=0, minutes=0, tests=0, calendar_minutes=0)
    equation_help = c.execute(
        """SELECT h.question_id,h.answer,h.hint_count,h.mistake_count,h.created_at
           FROM mobile_equation_help h
           JOIN student_counselor_assignments a ON a.id=h.assignment_id
           JOIN counselors co ON co.id=a.counselor_id
           WHERE a.student_id=? AND a.counselor_id=? AND a.active=1 AND co.active=1
           ORDER BY h.created_at DESC,h.rowid DESC LIMIT 45""", (student_id, co["id"]),
    ).fetchall()
    meetings = db.upcoming_meetings(c, s["assignment_id"])
    thread, cursor = advisor_messages.message_page(c, s["assignment_id"], before)
    notes = c.execute("SELECT note,created_at FROM counselor_notes WHERE student_id=? ORDER BY id DESC LIMIT 25", (student_id,)).fetchall()
    followups = c.execute("SELECT id,followup_type,priority,due_at,note,created_at FROM followups WHERE student_id=? AND status='open' ORDER BY id DESC LIMIT 40", (student_id,)).fetchall()
    c.close()
    rrows = "".join(f"<tr><td>{_esc(r['report_date'])}</td><td>{float(r['study_hours'] or 0):.1f}</td><td>{float(r['plan_execution'] or 0):.0f}%</td><td>{int(r['practice_count'] or 0)}</td><td>{_esc(r['main_problem'])}</td><td>{_esc(r['mood'] or '—')}</td><td>{_esc(r['stress'] or '—')}</td><td>{_esc(r['motivation'] or '—')}</td><td>{_esc(r['status'])}</td></tr>" for r in reports)
    labels = {"study": "مطالعه", "practice": "تمرین", "review": "مرور", "video": "ویدئو"}
    plan_token = req.session.get("plan_csrf")
    if not plan_token:
        plan_token = secrets.token_urlsafe(24)
        req.session["plan_csrf"] = plan_token
    request_labels = {
        "review": "درخواست کمک برای مرور",
        "plan": "درخواست تنظیم برنامه",
    }
    def result_label(row):
        if not row["live_json"]:
            return "—"
        live = json.loads(row["live_json"])
        prefix = "مشاور" if live["ref"].startswith(("c-", "h-")) else "شخصی" if live["ref"] else "آزاد"
        return (f"{prefix} · {_esc(live['topic'])} · {live['answered']} تشریحی"
                f"<br>هدف · {live['minutes']} دقیقه، {live['tests']} تست، {live['written']} تشریحی")

    mrows = "".join(
        f"<tr><td>{_esc(r['client_created_at'])}</td><td>{_esc(r['subject'])}</td>"
        f"<td>{_esc(labels.get(r['activity_type']))}</td><td>{r['duration_minutes']}</td>"
        f"<td>{r['test_count']}</td><td>{result_label(r)}</td><td>{_esc(request_labels.get(r['topic'], ''))}<form method='post' action='/counselor/student/{student_id}/feedback'>"
        f"<input type='hidden' name='event_id' value='{_esc(r['event_id'])}'>"
        f"<input type='hidden' name='csrf' value='{_esc(plan_token)}'>"
        f"<textarea name='message' aria-label='بازخورد برای {_esc(r['subject'])}' maxlength='1000' required>"
        f"{_esc(r['message'])}</textarea><button>ارسال بازخورد</button></form></td></tr>"
        for r in mobile_reports
    )
    pending = next((r for r in mobile_reports if r["topic"] and not r["message"]), None)
    suggestion = ""
    if pending:
        action = COACHING_TOPICS[pending["topic"]]
        suggestion = (
            f'<p class="muted">پیشنهاد برای برنامه: یک نوبت کوتاه برای '
            f'{_esc(action)} درس «{_esc(pending["subject"])}» در نظر بگیرید. '
            f'این درس در درخواست بی‌پاسخ دانش‌آموز آمده است.</p>'
        )
    context = db.mobile_counselor_plan(student_id)
    plan = context["plan"]
    if not context["assignment"] or context["assignment"]["id"] != s["assignment_id"]:
        plan = None
    historical = bool(plan and plan["from_week"] > saturday.isoformat())
    if historical:
        plan = next((p for p in plan["history"] if p["from_week"] <= saturday.isoformat()), None)
    plan_status = "هنوز برنامه‌ای منتشر نشده است."
    if historical:
        plan_status = '<a href="/counselor/student/%s">بازگشت به هفتهٔ جاری</a> · برای این هفته برنامه‌ای منتشر نشده است.' % student_id
    cells = []
    week_label = " تا ".join(v.strftime("%Y/%m/%d") for v in (saturday, saturday + timedelta(days=6)))
    if plan:
        receipt = plan["received_at"]
        state = "دریافت توسط دانش‌آموز تأیید شده" if receipt else "در انتظار تأیید دریافت"
        plan_status = f"{_esc(plan['title'])} · {state}"
        plan_status += "".join(
            f"<br>{_esc(task['due'])} · {_esc(task['title'])} · "
            + ("انجام شد" if task["completed"] else "در انتظار انجام")
            for task in plan["tasks"] if _active_lesson(s,task["title"],task["due"])
        )
        progress = {(r["ref"], r["day"]): r for r in week_results}
        plan_status += (f'<form method="get"><label>هفتهٔ برنامه زنده <input type="date" name="live_week" '
                        f'value="{selected.isoformat()}"></label><button>نمایش هفته</button></form>'
                        '<details><summary>جزئیات عملکرد منتشرشده</summary><div style="overflow:auto"><table id="live-plan"><tr><th>روز</th><th>بازه</th>'
                        '<th>درس و مبحث</th><th>دقیقه</th><th>تست</th><th>تشریحی</th><th>وضعیت</th></tr>')
        for i, block in enumerate(plan["schedule"]):
            day, start, end, subject = block[:4]
            if day not in PLAN_DAYS or not isinstance(start, int) or not isinstance(end, int):
                continue
            topic, tests, written = block[4:7] if len(block) >= 7 else ("", 0, 0)
            when = (saturday + timedelta(days=PLAN_DAYS.index(day))).isoformat()
            if not _active_lesson(s,subject,when):
                continue
            result = progress.get((f"c-{plan['id']}-{i}", when))
            goals = (end-start, tests, written)
            actual = tuple(result[k] if result else 0 for k in ("minutes", "tests", "answered"))
            cells.append(dict(ref=f"c-{plan['id']}-{i}",date=when,day=PLAN_DAYS.index(day), start=start, end=end, subject=subject, topic=topic,
                              tests=tests, written=written, actual=actual, notes=block[7] if len(block)>7 else "",
                              row=block[8] if len(block)>8 else None))
            status = "انجام شد" if all(a >= b for a,b in zip(actual,goals)) else "در جریان" if result else "در انتظار"
            counts = "".join(f"<td>{a} از {b}</td>" for a,b in zip(actual,goals))
            plan_status += (f"<tr><td>{day}<br>{when}</td><td dir='ltr'>{start//60:02}:{start%60:02} – "
                            f"{end//60:02}:{end%60:02}</td><td>{_esc(subject)} · {_esc(topic)}</td>"
                            f"{counts}<td>{status}</td></tr>")
        plan_status += "</table></div></details>"
    status_url = (f"/counselor/student/{student_id}/week-status?saturday={saturday.isoformat()}"
                  f"&assignment={s['assignment_id']}")
    planner = Path(__file__).with_name("weekly_planner.html").read_text(encoding="utf-8").replace(
        "__DATA__", _esc(json.dumps({"status":status_url,"cells":cells,"days":PLAN_DAYS,"label":week_label,"historical":historical}, ensure_ascii=False)))
    old_tasks = "\n".join(f"{v['due']} | {v['title']}" for v in plan["tasks"]
                          if _active_lesson(s,v["title"],v["due"])) if plan else ""
    equations = {
        "balance-1": "3x + 5 = 20", "brackets-1": "2(x − 4) = 12",
        "balance-2": "4x − 7 = 17", "brackets-2": "3(x + 2) = 21",
        "balance-3": "5x + 6 = 1", "brackets-3": "4(x − 2) = 16",
        "balance-4": "7x − 3 = 4x + 12", "brackets-4": "2(x + 4) = x + 13",
    }
    help_rows = "".join(
        f"<li><bdi dir='ltr'>{_esc(equations.get(h['question_id'], h['question_id']))}</bdi>"
        f" · پاسخ: {_esc(h['answer'] if h['answer'] is not None else '—')}"
        f" · سرنخ: {h['hint_count']} · خطا: {h['mistake_count']}"
        f" · <span class='muted'>{_esc(h['created_at'])}</span></li>"
        for h in equation_help
    )
    help_card = f'<div class="card"><h3>محل توقف در تمرین معادله</h3><ul>{help_rows}</ul></div>' if help_rows else ""
    meeting_fields = (f'<input type="hidden" name="csrf" value="{_esc(plan_token)}">'
                      f'<input type="hidden" name="assignment_id" value="{s["assignment_id"]}">')
    meeting_action = f'/counselor/student/{student_id}/meetings'
    meeting_rows = []
    for value in meetings:
        local = datetime.strptime(value, "%Y-%m-%dT%H:%MZ").replace(tzinfo=timezone.utc).astimezone(ZoneInfo("Asia/Tehran"))
        meeting_rows.append(f'<form method="post" action="{meeting_action}">{meeting_fields}'
                            f'<input type="hidden" name="starts" value="{local:%Y-%m-%dT%H:%M}">'
                            f'{local:%Y-%m-%d %H:%M} <button name="action" value="cancel">لغو جلسه</button></form>')
    def composer(reply_to=None):
        label = "ارسال پیام" if reply_to is None else "ارسال پاسخ"
        return f"""<form method="post" enctype="multipart/form-data" action="/counselor/student/{student_id}/messages">
        <input type="hidden" name="csrf" value="{_esc(plan_token)}">
        <input type="hidden" name="assignment_id" value="{s['assignment_id']}">
        <input type="hidden" name="event_id" value="{secrets.token_hex(16)}">
        <input type="hidden" name="reply_to" value="{_esc(reply_to)}">
        <textarea name="text" aria-label="{label}" maxlength="1000"></textarea>
        <label>صوت یا پیوست (AAC، WAV، PDF، PNG، JPEG)<input type="file" name="audio" accept=".aac,.wav,.pdf,.png,.jpg,.jpeg"></label>
        <button>{label}</button></form>"""

    message_rows = []
    for message in thread:
        mid = message["id"]
        kind = "دانش‌آموز" if message["author"] == "student" else "مشاور"
        audio = (f"<audio controls preload='none' src='/counselor/student/{student_id}/messages/{mid}/audio'></audio>"
                 if message["has_audio"] else "")
        attachment = (f"<a href='/counselor/student/{student_id}/messages/{mid}/attachment'>دریافت پیوست</a>"
                      if message["attachment_type"] else "")
        receipt = "<small>خوانده شد</small>" if message["read_at"] else ""
        if not receipt and message["author"] == "student":
            receipt = (f"<form method='post' action='/counselor/student/{student_id}/messages/{mid}/read'>"
                       f"<input type='hidden' name='csrf' value='{_esc(plan_token)}'><button>خواندم</button></form>")
        reply = composer(mid) if message["author"] == "student" else ""
        message_rows.append(f"<li id='message-{mid}'>{kind} · {_esc(message['created_at'])}"
                            f"<p>{_esc(message['text'])}</p>{audio}{attachment}{receipt}{reply}</li>")
    navigation = ""
    if before is not None:
        navigation += f"<a href='/counselor/student/{student_id}#messages'>تازه‌ترین پیام‌ها</a> "
    if cursor:
        navigation += f"<a href='/counselor/student/{student_id}?before={cursor}#messages'>پیام‌های قدیمی‌تر</a>"
    advisor_card = f'<div class="card"><h3 id="messages">پیام‌های Apex360</h3>{composer()}<ul>{"".join(message_rows)}</ul>{navigation}</div>'
    nrows = "".join(f"<li>{_esc(n['note'])} <span class='muted'>({_esc(n['created_at'])})</span></li>" for n in notes)
    furows = "".join(f"<tr><td>{_esc(f['followup_type'])}</td><td>{_esc(f['priority'])}</td><td>{_esc(f['due_at'] or '—')}</td><td>{_esc(f['note'])}</td><td><form method='post' action='/counselor/followup/{f['id']}/complete'><input type='hidden' name='student_id' value='{student_id}'><button>تکمیل شد</button></form></td></tr>" for f in followups)
    body = f"""<h2>پرونده {_esc(s['first_name'])} {_esc(s['last_name'])}</h2><p>پایه: {_esc(s['grade'])} | رشته: {_esc(s['track'])}</p>
<div class="card"><h3>مطالعهٔ ثبت‌شده در Apex360</h3>
<p>از شنبه تا امروز به وقت تهران · {summary['calendar_minutes']} دقیقه با احتساب مطالعهٔ آزاد</p>
<h4>هفت روز اخیر در مقایسه با هفت روز پیش از آن</h4>
<p>{summary['reports']} گزارش · {summary['study_days']} روز فعالیت · {summary['minutes']} دقیقه · {summary['tests']} تست ثبت‌شده</p><small>{_esc(followup_hint)}</small></div>
{help_card}
{advisor_card}
<div class="card" id="meetings"><h3>جلسات مشاوره</h3>{"".join(meeting_rows)}
<form method="post" action="{meeting_action}">{meeting_fields}<label>تاریخ میلادی و ساعت تهران
<input type="datetime-local" name="starts" required></label><button name="action" value="schedule">ثبت جلسه</button></form></div>
<div class="card"><h3>ثبت یادداشت مشاور</h3><form method="post" action="/counselor/student/{student_id}/note"><textarea name="note" required maxlength="4000" placeholder="خلاصه جلسه، نکته مهم، اقدام بعدی..."></textarea><button>ثبت یادداشت</button></form></div>
<div class="card"><h3>ثبت پیگیری جدید</h3><form method="post" action="/counselor/student/{student_id}/followup"><label>نوع پیگیری</label><select name="followup_type"><option value="general">عمومی</option><option value="study_plan">برنامه درسی</option><option value="parent_contact">تماس با والدین</option><option value="daily_report_followup">گزارش روزانه</option></select><label>اولویت</label><select name="priority"><option value="normal">عادی</option><option value="high">بالا</option><option value="urgent">فوری</option></select><label>زمان پیگیری (اختیاری)</label><input name="due_at" placeholder="2026-10-12 16:00"><label>یادداشت</label><textarea name="note" maxlength="2000"></textarea><button>ثبت پیگیری</button></form></div>
<div class="card"><h3>انتشار برنامه مشاور در Apex360</h3><div>{plan_status}</div>{suggestion}{planner}
<form method="post" action="/counselor/student/{student_id}/plan">
<input type="hidden" name="csrf" value="{_esc(plan_token)}">
<label>عنوان برنامه<input name="title" maxlength="100" required value="{_esc(plan['title'] if plan else '')}"></label>
<label>هر فعالیت در یک خط با قالب روز | شروع | پایان | درس و در صورت نیاز سه ستون مبحث | تست | تشریحی
<textarea name="schedule" maxlength="36000" required placeholder="شنبه | ۱۶:۰۰ | ۱۶:۴۵ | ریاضی | معادله | ۱۲ | ۳"></textarea></label>
<p class="muted">بازه‌ها به ترتیب هفته مرتب می‌شوند. بازه‌های یک روز نباید هم‌پوشانی داشته باشند.</p>
<label>تکلیف‌ها (اختیاری)، هر خط: تاریخ میلادی | شرح
<textarea name="tasks" maxlength="4000" placeholder="2026-12-09 | حل تمرین‌های معادله">{_esc(old_tasks)}</textarea></label>
<label>پیشنهاد قابل اشتراک با خانواده (اختیاری)<textarea name="family_advice" maxlength="500">{_esc(plan.get('family_advice') if plan else '')}</textarea></label>
<button>انتشار برنامه</button></form></div>
<h3 id="apex-reports">گزارش‌های Apex360</h3><table><tr><th>زمان (UTC)</th><th>درس</th><th>فعالیت</th><th>دقیقه</th><th>تست</th><th>برنامه و تشریحی</th><th>بازخورد دانش‌آموز</th></tr>{mrows or '<tr><td colspan="7">هنوز گزارشی دریافت نشده است.</td></tr>'}</table>
<h3>یادداشت‌های اخیر</h3><ul>{nrows or '<li>یادداشتی ثبت نشده است.</li>'}</ul>
<h3>پیگیری‌های باز</h3><table><tr><th>نوع</th><th>اولویت</th><th>زمان</th><th>یادداشت</th><th>عملیات</th></tr>{furows or '<tr><td colspan="5">پیگیری بازی وجود ندارد.</td></tr>'}</table>
<h3>گزارش‌های روزانه</h3><table><tr><th>تاریخ</th><th>ساعت</th><th>اجرای برنامه</th><th>تمرین</th><th>مشکل اصلی</th><th>حال روحی</th><th>استرس</th><th>انگیزه</th><th>وضعیت</th></tr>{rrows or '<tr><td colspan="9">گزارشی ثبت نشده است.</td></tr>'}</table>
<p><a class="btn" href="/counselor">بازگشت به داشبورد</a></p>"""
    return _page("پرونده دانش‌آموز", body, co)

def _owns(counselor_id, student_id):
    c = db.conn()
    row = c.execute("SELECT 1 FROM student_counselor_assignments WHERE counselor_id=? AND student_id=? AND active=1 LIMIT 1", (counselor_id, student_id)).fetchone()
    c.close()
    return bool(row)

@router.get("/counselor/student/{student_id}/messages/{message_id}/audio")
def advisor_audio(req: Request, student_id: int, message_id: int):
    counselor = _guard(req)
    if not counselor:
        raise HTTPException(404, "audio_unavailable")
    audio = advisor_messages.read_audio(student_id, message_id, counselor_id=counselor["id"])
    if audio is None:
        raise HTTPException(404, "audio_unavailable")
    return Response(audio, media_type=advisor_messages.audio_mime(audio),
                    headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"})



@router.get("/counselor/student/{student_id}/messages/{message_id}/attachment")
def advisor_attachment(req: Request, student_id: int, message_id: int):
    counselor = _guard(req)
    row = None if not counselor else advisor_messages.read_attachment(
        student_id, message_id, counselor_id=counselor["id"],
    )
    if row is None:
        raise HTTPException(404, "attachment_unavailable")
    name = advisor_messages.attachment_filename(row["media_type"])
    return Response(row["payload"], media_type="application/octet-stream", headers={
        "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
        "Content-Disposition": f'attachment; filename="{name}"',
    })


@router.post("/counselor/student/{student_id}/messages/{message_id}/read")
def mark_student_message_read(req: Request, student_id: int, message_id: int, csrf: str = Form(...)):
    counselor = _guard(req)
    token = req.session.get("plan_csrf")
    if not counselor or not token or not secrets.compare_digest(csrf.encode(), token.encode()):
        raise HTTPException(403, "invalid_session")
    if not advisor_messages.mark_read(student_id, message_id, counselor_id=counselor["id"]):
        raise HTTPException(404, "message_unavailable")
    return RedirectResponse(f"/counselor/student/{student_id}?before={message_id + 1}#message-{message_id}", status_code=303)


@router.post("/counselor/student/{student_id}/messages")
async def advisor_reply(req: Request, student_id: int):
    counselor = await run_in_threadpool(_guard, req)
    if not counselor:
        raise HTTPException(403, "invalid_session")
    body = bytearray()
    async for chunk in req.stream():
        if len(body) + len(chunk) > advisor_messages.MAX_AUDIO_BYTES + 16_384:
            raise HTTPException(413, "message_too_large")
        body.extend(chunk)

    async def receive():
        return {"type": "http.request", "body": bytes(body), "more_body": False}

    async with Request(req.scope, receive).form(max_files=1, max_fields=5) as form:
        token = req.session.get("plan_csrf")
        csrf = form.get("csrf")
        if not token or not isinstance(csrf, str) or not secrets.compare_digest(token.encode(), csrf.encode()):
            raise HTTPException(403, "invalid_session")
        event_id = form.get("event_id")
        text = form.get("text", "")
        if (not isinstance(text, str) or len(text) > 1000 or not isinstance(event_id, str)
                or not advisor_messages.EVENT_ID.fullmatch(event_id)):
            raise HTTPException(422, "invalid_message")
        try:
            assignment_id = int(form["assignment_id"])
            target = form.get("reply_to")
            reply_to = int(target) if target else None
        except (ValueError, KeyError, TypeError):
            raise HTTPException(422, "invalid_message")
        upload = form.get("audio")
        media = await upload.read(advisor_messages.MAX_AUDIO_BYTES + 1) if isinstance(upload, UploadFile) and upload.filename else None
        audio = media if media is not None and advisor_messages.valid_audio(media) else None
        attachment = media if media is not None and advisor_messages.attachment_type(media) else None
        if (media is not None and audio is None and attachment is None) or (media is None and not text.strip()):
            raise HTTPException(422, "invalid_message")
        outcome, _ = await run_in_threadpool(
            advisor_messages.save, student_id, assignment_id, event_id, "counselor", text.strip(),
            audio, counselor_id=counselor["id"], reply_to=reply_to, attachment=attachment,
        )
    if outcome != "saved":
        raise HTTPException({"unavailable": 404, "conflict": 409, "full": 429}[outcome], outcome)
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)


@router.post("/counselor/student/{student_id}/meetings")
def change_meeting(req: Request, student_id: int, starts: str = Form(..., max_length=16),
                   assignment_id: int = Form(...), csrf: str = Form(...), action: str = Form(...)):
    counselor = _guard(req)
    token = req.session.get("plan_csrf")
    if not counselor or not token or not secrets.compare_digest(csrf.encode(), token.encode()):
        raise HTTPException(403, "invalid_form_token")
    try:
        local = datetime.strptime(starts, "%Y-%m-%dT%H:%M").replace(tzinfo=ZoneInfo("Asia/Tehran"))
        utc = local.astimezone(timezone.utc)
    except (ValueError, OverflowError):
        raise HTTPException(422, "invalid_meeting_time")
    if action not in ("schedule", "cancel") or (action == "schedule" and utc <= datetime.now(timezone.utc)):
        raise HTTPException(422, "invalid_meeting")
    slot = (assignment_id, utc.strftime("%Y-%m-%dT%H:%MZ"))
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        active = advisor_messages.assignment(c, student_id, counselor_id=counselor["id"])
        if not active or active["id"] != assignment_id:
            raise HTTPException(404, "inactive_assignment")
        if action == "schedule":
            c.execute("INSERT INTO counselor_meetings VALUES(?,?) ON CONFLICT DO NOTHING", slot)
        else:
            c.execute("DELETE FROM counselor_meetings WHERE assignment_id=? AND starts_at=?", slot)
    return RedirectResponse(f"/counselor/student/{student_id}#meetings", status_code=303)


@router.post("/counselor/student/{student_id}/plan")
def publish_plan(req: Request, student_id: int, title: str = Form(..., max_length=100),
                 schedule: str = Form(..., max_length=36000), csrf: str = Form(...),
                 tasks: str = Form("", max_length=4000), family_advice: str = Form("", max_length=500)):
    counselor = _guard(req)
    if not counselor:
        return RedirectResponse("/counselor/login", status_code=303)
    token = req.session.get("plan_csrf")
    if not token or not secrets.compare_digest(token.encode(), csrf.encode()):
        raise HTTPException(403, "invalid_form_token")
    blocks = []
    positions = set()
    for line in schedule.splitlines():
        if not line.strip():
            continue
        fields = [value.strip() for value in line.split("|")]
        if len(fields) not in (4, 7, 9):
            raise HTTPException(422, "invalid_plan_row")
        day, start, end, subject = fields[:4]
        extra = []
        if len(fields) >= 7:
            counts = [v.translate(PLAN_DIGITS) or "0" for v in fields[5:7]]
            if len(fields[4]) > 100 or any(not re.fullmatch(r"[0-9]{1,4}", v) or int(v)>1000 for v in counts):
                raise HTTPException(422, "invalid_plan_goals")
            extra = [fields[4], *map(int, counts)]
        day = "سه‌شنبه" if day == "سه شنبه" else day
        if len(fields) == 9:
            position = fields[8].translate(PLAN_DIGITS)
            if len(fields[7]) > 240 or not re.fullmatch(r"[0-9]{1,2}", position) or (day, int(position)) in positions:
                raise HTTPException(422, "invalid_week_cell")
            positions.add((day, int(position)))
            extra.extend([fields[7], int(position)])
        start, end = start.translate(PLAN_DIGITS), end.translate(PLAN_DIGITS)
        if (day not in PLAN_DAYS or not 1 <= len(subject) <= 80
                or not all(re.fullmatch(r"(?:[01][0-9]|2[0-3]):[0-5][0-9]", t) for t in (start, end))
                or start >= end):
            raise HTTPException(422, "invalid_plan_row")
        start_hour, start_minute = map(int, start.split(":"))
        end_hour, end_minute = map(int, end.split(":"))
        blocks.append([day, 60 * start_hour + start_minute, 60 * end_hour + end_minute, subject, *extra])
    if not title.strip() or not 1 <= len(blocks) <= 60:
        raise HTTPException(422, "invalid_plan")
    blocks.sort(key=lambda block: (PLAN_DAYS.index(block[0]), block[1]))
    for previous, following in zip(blocks, blocks[1:]):
        if previous[0] == following[0] and previous[2] > following[1]:
            raise HTTPException(422, "overlapping_plan_blocks")
    dated = []
    for line in tasks.splitlines():
        if not line.strip():
            continue
        due, sep, label = (part.strip() for part in line.partition("|"))
        due = due.translate(PLAN_DIGITS)
        try:
            if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", due):
                raise ValueError()
            date.fromisoformat(due)
        except ValueError:
            raise HTTPException(422, "invalid_task_date")
        if not sep or not 1 <= len(label) <= 150:
            raise HTTPException(422, "invalid_task")
        dated.append({"due": due, "title": label})
    if len(dated) > 30:
        raise HTTPException(422, "too_many_tasks")
    dated.sort(key=lambda task: task["due"])
    if not db.publish_counselor_plan(student_id, counselor["id"], title.strip(), blocks, dated, family_advice.strip()):
        raise HTTPException(403, "student_not_assigned")
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)


@router.post("/counselor/student/{student_id}/feedback")
def report_feedback(req: Request, student_id: int,
                    event_id: str = Form(..., min_length=16, max_length=100),
                    message: str = Form(..., min_length=1, max_length=1000),
                    csrf: str = Form(..., max_length=128)):
    counselor = _guard(req)
    if not counselor:
        raise HTTPException(401, "counselor_login_required")
    token = req.session.get("plan_csrf")
    if not token or not secrets.compare_digest(token.encode(), csrf.encode()):
        raise HTTPException(403, "invalid_form_token")
    if not message.strip():
        raise HTTPException(422, "feedback_required")
    if not db.write_mobile_feedback(student_id, event_id, counselor["id"], message.strip()):
        raise HTTPException(404, "report_not_available")
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)


@router.post("/counselor/student/{student_id}/note")
def add_note(req: Request, student_id: int, note: str = Form(...)):
    co = _guard(req)
    if not co: return RedirectResponse("/counselor/login", status_code=303)
    note = note.strip()[:4000]
    if note and _owns(co["id"], student_id): db.add_counselor_note(student_id, co["id"], note)
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)

@router.post("/counselor/student/{student_id}/followup")
def add_followup(req: Request, student_id: int, followup_type: str = Form("general"), priority: str = Form("normal"), due_at: str = Form(""), note: str = Form("")):
    co = _guard(req)
    if not co: return RedirectResponse("/counselor/login", status_code=303)
    types = {"general", "study_plan", "parent_contact", "daily_report_followup"}
    priorities = {"normal", "high", "urgent"}
    if _owns(co["id"], student_id):
        db.create_followup(student_id, followup_type if followup_type in types else "general", priority if priority in priorities else "normal", due_at.strip()[:40] or None, note.strip()[:2000], counselor_id=co["id"])
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)

@router.post("/counselor/followup/{followup_id}/complete")
def finish_followup(req: Request, followup_id: int, student_id: int = Form(...)):
    co = _guard(req)
    if not co: return RedirectResponse("/counselor/login", status_code=303)
    if _owns(co["id"], student_id):
        c = db.conn()
        c.execute("""UPDATE followups SET status='completed',completed_at=CURRENT_TIMESTAMP
            WHERE id=? AND student_id=? AND counselor_id=? AND status='open'""", (followup_id, student_id, co["id"]))
        c.commit()
        c.close()
    return RedirectResponse(f"/counselor/student/{student_id}", status_code=303)
