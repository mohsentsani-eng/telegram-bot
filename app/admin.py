from contextlib import closing
import os
import hashlib
import csv
import io
import secrets
import html
import json
import sqlite3

from fastapi import FastAPI, Request, Form, UploadFile, File, HTTPException
from fastapi.responses import HTMLResponse, RedirectResponse, StreamingResponse
from starlette.middleware.sessions import SessionMiddleware

from . import db, student_credentials
from . import psych_access
from .counselor_portal import router as counselor_router, _hash_password
from .mobile_api import router as mobile_router


app = FastAPI(title="Taranom Hamdeli Admin")
app.add_middleware(
    SessionMiddleware,
    secret_key=os.getenv("ADMIN_SECRET") or secrets.token_urlsafe(48),
    https_only=True,
)

app.include_router(counselor_router)
app.include_router(mobile_router)


@app.middleware("http")
async def protect_private_responses(request: Request, call_next):
    response = await call_next(request)
    if request.url.path.startswith(("/admin", "/counselor", "/api/v1/mobile")):
        response.headers["Cache-Control"] = "no-store"
    return response


def esc(x):
    return html.escape(str(x or ""))


def auth(req: Request):
    return bool(req.session.get("admin"))


def guard(req: Request):
    return None if auth(req) else RedirectResponse("/admin/login", status_code=303)


@app.get("/", response_class=HTMLResponse)
def public_home():
    return HTMLResponse("""<!doctype html>
<html lang="fa" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>مرکز خدمات روانشناسی و مشاوره ترنم همدلی | سبزوار</title>
<meta name="description" content="مرکز خدمات روانشناسی و مشاوره ترنم همدلی در سبزوار؛ مشاوره تحصیلی، برنامه‌ریزی درسی، ارزیابی اولیه و راهنمایی انتخاب رشته.">
<meta name="robots" content="index,follow"><link rel="canonical" href="https://telegram-bot-production-5605.up.railway.app/">
<style>body{font-family:Tahoma,Arial,sans-serif;margin:0;background:#f5f7fb;color:#172033;line-height:2}main{max-width:900px;margin:40px auto;padding:24px}.panel{background:#fff;border:1px solid #e2e8f0;border-radius:18px;padding:24px;margin-bottom:18px}h1,h2{color:#174ea6}a.button{display:inline-block;background:#174ea6;color:white;text-decoration:none;padding:10px 18px;border-radius:10px;margin:6px 4px}footer{color:#64748b;font-size:13px;text-align:center}</style>
</head><body><main><section class="panel"><h1>ترنم همدلی؛ همراه دانش‌آموز و خانواده در مسیر رشد تحصیلی</h1>
<p>مرکز خدمات روانشناسی و مشاوره ترنم همدلی در سبزوار؛ مشاوره تحصیلی، برنامه‌ریزی درسی، مهارت‌های یادگیری و راهنمایی انتخاب رشته.</p>
<a class="button" href="https://t.me/TaranomHamDeliBot">ورود به ربات آموزشی ترنم همدلی</a> <a class="button" href="https://t.me/tarnoomhamdeli">کانال آموزشی</a></section>
<section class="panel"><h2>خدمات ما</h2><ul><li>مشاوره تحصیلی و برنامه‌ریزی درسی</li><li>ارزیابی اولیه توانمندی‌ها و مهارت‌های یادگیری</li><li>راهنمایی انتخاب رشته نهم و کنکور</li><li>پیگیری روند مطالعه و همکاری با خانواده‌ها</li></ul></section>
<section class="panel"><h2>تماس با مرکز</h2><p>سبزوار، کاشفی شمالی، کاشفی ۱۴، پلاک ۱۷</p><p>تلفن: <a href="tel:05144244845">۰۵۱-۴۴۲۴۴۸۴۵</a></p></section>
<footer>مرکز خدمات روانشناسی و مشاوره ترنم همدلی — سبزوار</footer></main></body></html>""", media_type="text/html; charset=utf-8")

@app.get("/panel-moshaveran", response_class=HTMLResponse)
def public_counselor_landing():
    return HTMLResponse("""<!doctype html>
<html lang="fa" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>پنل مشاوران ترنم همدلی | ورود مشاور تحصیلی</title>
<meta name="description" content="صفحه رسمی پنل مشاوران مرکز ترنم همدلی؛ دسترسی مشاوران به پرونده‌های تخصیص‌یافته دانش‌آموزان، گزارش‌های روزانه، یادداشت جلسات و پیگیری تحصیلی.">
<meta name="robots" content="index,follow">
<link rel="canonical" href="https://telegram-bot-production-5605.up.railway.app/panel-moshaveran">
<style>body{font-family:Tahoma,Arial,sans-serif;margin:0;background:#f5f7fb;color:#172033;line-height:2}main{max-width:850px;margin:36px auto;padding:20px}.card{background:#fff;border:1px solid #e2e8f0;border-radius:16px;padding:24px;margin:16px 0}h1,h2{color:#174ea6}a.button{display:inline-block;background:#174ea6;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;margin:8px 0}footer{color:#64748b;font-size:13px}</style>
</head><body><main><section class="card">
<h1>پنل مشاوران ترنم همدلی</h1>
<p>صفحه رسمی ورود مشاوران مرکز خدمات روانشناسی و مشاوره ترنم همدلی. این پنل برای پیگیری تحصیلی، مشاهده گزارش‌های روزانه و ثبت یادداشت و برنامه پیگیری دانش‌آموزانی است که به مشاور تخصیص داده شده‌اند.</p>
<a class="button" href="/counselor/login">ورود امن به پنل مشاوران</a>
</section><section class="card"><h2>امکانات پنل</h2><ul>
<li>مشاهده پرونده دانش‌آموزان تخصیص‌یافته به مشاور</li>
<li>بررسی گزارش‌های روزانه مطالعه و روند اجرای برنامه</li>
<li>ثبت یادداشت جلسات مشاوره و پیگیری‌های بعدی</li>
<li>دریافت اعلان تلگرام برای گزارش‌های جدید، در صورت تنظیم حساب</li>
</ul><p>دسترسی به پرونده‌ها نیازمند حساب کاربری اختصاصی است. اطلاعات پرونده دانش‌آموزان عمومی نیست و فقط پس از ورود معتبر نمایش داده می‌شود.</p></section>
<section class="card"><h2>مرکز خدمات روانشناسی و مشاوره ترنم همدلی</h2><p>سبزوار، کاشفی شمالی، کاشفی ۱۴، پلاک ۱۷</p><p>تلفن: <a href="tel:05144244845">۰۵۱-۴۴۲۴۴۸۴۵</a></p><a href="/">وب‌سایت ترنم همدلی</a></section>
<footer>ترنم همدلی — پنل مشاوران</footer></main></body></html>""", media_type="text/html; charset=utf-8")


@app.get("/robots.txt", response_class=HTMLResponse)
def robots_txt():
    return HTMLResponse("User-agent: *\nAllow: /\nDisallow: /admin\nDisallow: /counselor/\nSitemap: https://telegram-bot-production-5605.up.railway.app/sitemap.xml\n", media_type="text/plain; charset=utf-8")

@app.get("/sitemap.xml", response_class=HTMLResponse)
def sitemap_xml():
    return HTMLResponse('<?xml version="1.0" encoding="UTF-8"?>' '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>https://telegram-bot-production-5605.up.railway.app/</loc></url><url><loc>https://telegram-bot-production-5605.up.railway.app/panel-moshaveran</loc></url></urlset>', media_type="application/xml; charset=utf-8")

def page(title: str, body: str) -> HTMLResponse:
    nav = """
    <div class="nav">
      <a href="/admin">داشبورد</a>
      <a href="/admin/students">دانش‌آموزان</a>
      <a href="/admin/counselors">مشاوران</a>
      <a href="/admin/questions">بانک سؤال</a>
      <a href="/admin/question/new">افزودن سؤال</a>
      <a href="/admin/import">ورود CSV</a>
      <a href="/admin/csv-template">قالب CSV</a>
      <a href="/admin/requests">درخواست‌ها</a>
      <a href="/admin/daily-reports">🌙 گزارش روزانه</a>
      <a href="/admin/marketing">📣 آمار بازاریابی</a>
      <a href="/admin/crm">📇 CRM و پیگیری</a>
      <a href="/admin/registrations">💰 ثبت‌نام خدمات</a>
      <a href="/admin/kpi">📈 KPI تیم</a>
      <a href="/admin/access">🔐 دسترسی و تمدید</a>
      <a href="/admin/access-search">🔎 جستجوی مستقیم دانش‌آموز و فعال‌سازی</a>
      <a href="/admin/psychology">🧠 ارزیابی روان‌شناختی</a>
    </div>
    """

    if db.CENTER_ID:
        core, more = nav.split('<a href="/admin/questions">', 1)
        nav = core + """
          <a class="btn primary" href="/admin/pilot">پایلوت و اتصال گوشی</a>
          <a href="/admin/student-accounts">ثبت دانش‌آموز</a>
          <form method="post" action="/admin/logout"><button>خروج</button></form>
        </div><details><summary>سایر خدمات مرکز</summary>
          <div class="nav"><a href="/admin/questions">""" + more + "</details>"

    css = """
    body{font-family:Tahoma,Arial,sans-serif;max-width:1400px;margin:24px auto;
         padding:0 16px;background:#f6f7fb;color:#222;line-height:1.8}
    .nav{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:20px}
    .nav a,.btn{background:#fff;padding:9px 13px;border-radius:10px;
                text-decoration:none;color:#1557b0;border:1px solid #e5e7eb}
    .btn.primary,button{background:#1557b0;color:#fff;border:0;cursor:pointer}
    .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:12px}
    .card{background:#fff;padding:18px;border-radius:14px;border:1px solid #e5e7eb}
    .n{font-size:30px;font-weight:bold}
    table{width:100%;border-collapse:collapse;background:#fff}
    th,td{padding:8px;border-bottom:1px solid #eee;text-align:right;font-size:13px;vertical-align:top}
    input,select,textarea{width:100%;box-sizing:border-box;padding:9px;margin:4px 0 10px;
                           border:1px solid #d0d5dd;border-radius:8px;font-family:inherit}
    textarea{min-height:100px}
    button{padding:10px 18px;border-radius:9px;font-family:inherit}
    .muted{color:#667085;font-size:13px}
    .ok{background:#ecfdf3;color:#027a48;padding:12px;border-radius:10px}
    .warn{background:#fffaeb;color:#b54708;padding:12px;border-radius:10px}
    .err{background:#fef3f2;color:#b42318;padding:12px;border-radius:10px}
    .code{direction:ltr;text-align:left;background:#111827;color:#e5e7eb;
          padding:12px;border-radius:10px;overflow:auto}
    .actions{display:flex;gap:8px;flex-wrap:wrap;margin:12px 0}
    """

    if db.CENTER_ID:
        css += """
        body{color:#193552;line-height:1.9;overflow-wrap:anywhere}
        .nav{gap:6px;align-items:center;margin:10px 0}
        summary{cursor:pointer;color:#115e69}
        h1{font-size:clamp(20px,4vw,27px)}h2{font-size:19px}
        .card{margin:12px 0}.n{font-size:clamp(20px,5vw,27px)}
        th{background:#e2f5f3;color:#075b56}
        @media(max-width:760px){table{display:block;overflow-x:auto}
        td,th{white-space:nowrap}body{padding:0 10px}.nav a,button{font-size:14px}}
        """

    html_doc = f"""<!doctype html>
<html lang="fa" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow,noarchive">\n<title>{esc(title)}</title>
<style>{css}</style>
</head>
<body>
{nav}
{body}
</body>
</html>"""

    # Explicitly return HTMLResponse so browsers never render the HTML source as plain text.
    return HTMLResponse(content=html_doc, media_type="text/html; charset=utf-8")


@app.get("/admin/login", response_class=HTMLResponse)
def login_page():
    return HTMLResponse(
        """<!doctype html><html lang="fa" dir="rtl"><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <body style="font-family:Tahoma;max-width:420px;margin:80px auto">
        <h2>ورود مدیر ترنم همدلی</h2>
        <form method="post">
        <input name="username" placeholder="نام کاربری" required>
        <input type="password" name="password" placeholder="رمز عبور" required>
        <button style="padding:10px 18px">ورود</button>
        </form></body></html>""",
        media_type="text/html; charset=utf-8",
    )


@app.post("/admin/login")
def login(
    req: Request,
    username: str = Form(...),
    password: str = Form(...),
):
    configured_user = os.getenv("ADMIN_USERNAME", "").strip()
    configured_pass = os.getenv("ADMIN_PASSWORD", "")
    if not configured_user or not configured_pass or not os.getenv("ADMIN_SECRET"):
        return page(
            "تنظیم امنیت",
            "<div class='err'>ورود مدیر تا زمان تنظیم ADMIN_USERNAME، ADMIN_PASSWORD و ADMIN_SECRET در تنظیمات محیط اجرا غیرفعال است.</div>",
        )
    good_user = secrets.compare_digest(username.encode(), configured_user.encode())
    good_pass = secrets.compare_digest(password.encode(), configured_pass.encode())

    if good_user and good_pass:
        req.session.clear()
        req.session["admin"] = True
        return RedirectResponse("/admin", status_code=303)

    return page(
        "خطای ورود",
        "<div class='err'><h2>نام کاربری یا رمز عبور اشتباه است.</h2>"
        "<a class='btn' href='/admin/login'>بازگشت</a></div>",
    )


def pilot_overview():
    with closing(db.conn()) as c:
        students = db.pilot_overview(c)
    coaches = {r["counselor_id"] for r in students if r["counselor_id"]}
    activated = sum(r["activated"] for r in students)
    received = sum(bool(r["received_at"]) for r in students)
    rows = []
    for r in students:
        status = "دریافت شد" if r["received_at"] else "منتظر دریافت" if r["plan_id"] else "منتشر نشده"
        rows.append(
            f"""<tr data-pilot-student="{r['id']}"><td><a href="/admin/student/{r['id']}/reports">
            {esc(r['first_name'])} {esc(r['last_name'])}</a></td><td>{'فعال' if r['activated'] else 'منتظر تغییر رمز'}</td>
            <td>{esc(r['coach'] or 'بدون تخصیص')}</td><td>{status}</td>
            <td>{r['today']}</td><td>{r['minutes']}</td><td>{r['messages']}</td>
            <td>{r['voices']}</td><td>{r['awaiting']}</td><td>{r['feedback']}</td></tr>""")
    return f"""<h1>پایش پایلوت Apex360</h1>
        <p>{len(students)} حساب مستقل · {activated} رمز فعال · {len(coaches)} مشاور دارای دانش‌آموز ·
        {received} تأیید دریافت آخرین برنامه</p>
        <div style="overflow:auto"><table><thead><tr><th>دانش‌آموز</th><th>ورود</th><th>مشاور</th><th>آخرین برنامه</th>
        <th>دقیقه امروز</th><th>دقیقه از شنبه</th><th>پیام‌ها</th><th>صوت دانش‌آموز</th>
        <th>بدون پاسخ مستقیم</th><th>بازخوردها</th></tr></thead><tbody>{''.join(rows)}</tbody></table></div>
        <p>زمان بر پایهٔ گزارش همگام‌شده به وقت ایران است. آمار ارتباط فقط مربوط به تخصیص فعلی است.
        تأیید دریافت، نشانهٔ اجرای برنامه نیست.</p>"""


@app.get("/admin", response_class=HTMLResponse)
def dashboard(req: Request):
    if (g := guard(req)):
        return g

    s = db.stats()
    body = f"""
    <h1>داشبورد مدیریت ترنم همدلی</h1>
    <div class="grid">
      <div class="card">دانش‌آموزان<div class="n">{s.get('students', 0)}</div></div>
      <div class="card">سؤالات فعال<div class="n">{s.get('questions', 0)}</div></div>
      <div class="card">ارزیابی‌ها<div class="n">{s.get('assessments', 0)}</div></div>
      <div class="card">درخواست‌های جدید<div class="n">{s.get('requests', 0)}</div></div>
    </div>
    <div class="actions">
      <a class="btn" href="/admin/marketing">📣 قیف جذب و لینک‌های کمپین</a>
      <a class="btn" href="/admin/daily-reports">🌙 گزارش روزانه و پیگیری مشاور</a>
      <a class="btn" href="/admin/questions/cleanup">🧹 قرنطینه تکراری‌های بانک</a>
      <a class="btn" href="/admin/questions/report">📊 گزارش پوشش مباحث</a>
    </div>
    <p class="muted">ورود CSV فقط اضافه می‌کند و داده‌های دانش‌آموزان را حذف نمی‌کند. پاک‌سازی تکراری‌ها یک عملیات جدا و قابل مشاهده است.</p>
    """
    return page("داشبورد", body)


@app.get("/admin/marketing", response_class=HTMLResponse)
def marketing(req: Request):
    if (g := guard(req)):
        return g

    m = db.marketing_stats()
    bot_username = os.getenv("BOT_USERNAME", "").strip().lstrip("@")
    base = f"https://t.me/{bot_username}" if bot_username else "https://t.me/YOUR_BOT_USERNAME"
    sources = m.get("sources", [])
    rows = ""
    for x in sources:
        rows += (
            f"<tr><td>{esc(x['source'])}</td><td>{x['starts']}</td>"
            f"<td>{x['registrations']}</td><td>{x['quick_completed']}</td>"
            f"<td>{x['channel_joins']}</td><td>{x['counseling_requests']}</td><td>{x['instagram_clicks']}</td></tr>"
        )

    campaigns = [
        ("پوستر گروه‌ها", "group_poster"),
        ("کانال والدین", "parent_channels"),
        ("کانال دانش‌آموزی", "student_channels"),
        ("اینستاگرام", "instagram"),
        ("پوستر مرکز", "center_poster"),
        ("معرفی دوستان", "share"),
    ]
    links = "".join(
        f"<tr><td>{esc(title)}</td><td><code>{esc(base+'?start='+code)}</code></td></tr>"
        for title, code in campaigns
    )

    body = f"""
    <h1>📣 قیف جذب و بازاریابی</h1>
    <div class="grid">
      <div class="card">شروع‌ها<div class="n">{m.get('starts',0)}</div></div>
      <div class="card">ثبت‌نام کامل<div class="n">{m.get('registrations',0)}</div></div>
      <div class="card">ارزیابی سریع کامل<div class="n">{m.get('quick_completed',0)}</div></div>
      <div class="card">عضویت تأییدشده کانال<div class="n">{m.get('channel_joins',0)}</div></div>
      <div class="card">درخواست مشاوره<div class="n">{m.get('counseling_requests',0)}</div></div>
      <div class="card">بازدید از مسیر اینستاگرام<div class="n">{m.get('instagram_views',0)}</div></div>
      <div class="card">کلیک ورود به اینستاگرام<div class="n">{m.get('instagram_clicks',0)}</div></div>
      <div class="card">بازگشت به بات<div class="n">{m.get('instagram_returned',0)}</div></div>
    </div>

    <h2>لینک‌های آماده کمپین</h2>
    <p class="muted">هر لینک منبع متفاوتی ثبت می‌کند تا بعداً مشخص شود کدام کانال/پوستر کاربر بیشتری آورده است.</p>
    <table><tr><th>کمپین</th><th>لینک</th></tr>{links}</table>

    <h2>عملکرد هر منبع</h2>
    <table>
      <tr><th>منبع</th><th>شروع</th><th>ثبت‌نام</th><th>ارزیابی سریع</th><th>عضویت کانال</th><th>درخواست مشاوره</th><th>اینستاگرام</th></tr>
      {rows if rows else '<tr><td colspan="7">هنوز داده‌ای ثبت نشده است.</td></tr>'}
    </table>

    <p class="muted">
      نکته: این آمار بر اساس رویدادهای ثبت‌شده در ربات است. یک کاربر می‌تواند چند بار /start بزند؛
      بنابراین «شروع‌ها» با «افراد یکتا» یکسان نیست.
    </p>
    """
    return page("آمار بازاریابی", body)


@app.get("/admin/students", response_class=HTMLResponse)
def students(req: Request, unassigned: bool = False, missing_reports: bool = False):
    if (g := guard(req)):
        return g

    with closing(db.conn()) as c:
        rows = c.execute(
            f"""WITH week AS ({db.MOBILE_WEEK_SQL})
               SELECT s.*, COALESCE(week.calendar_minutes,0) calendar_minutes, COALESCE(week.minutes,0) week_minutes, COALESCE(week.reports,0) week_reports, (SELECT co.name FROM student_counselor_assignments a
                            JOIN counselors co ON co.id=a.counselor_id AND co.active=1
                            WHERE a.student_id=s.id AND a.active=1
                            ORDER BY a.id DESC LIMIT 1) counselor_name
               FROM students s LEFT JOIN week ON week.student_id=s.id
               WHERE (?=0 OR (s.registered=1 AND COALESCE(week.reports,0)=0)) AND (?=0 OR (s.registered=1 AND NOT EXISTS (
                   SELECT 1 FROM student_counselor_assignments a
                   JOIN counselors co ON co.id=a.counselor_id AND co.active=1
                   WHERE a.student_id=s.id AND a.active=1
               ))) ORDER BY s.id DESC LIMIT 500""", (missing_reports,unassigned),
        ).fetchall()
    trs = "".join(
        f"<tr><td>{r['id']}</td>"
        f"<td>{esc(r['first_name'])} {esc(r['last_name'])}</td>"
        f"<td>{esc(r['grade'])}</td><td>{esc(r['track'])}</td>"
        f"<td>{esc(r['city'])}</td><td>{esc(r['phone'])}</td>"
        f"<td>{esc(r['referral_source'])}</td>"
        f"<td>{r['calendar_minutes']} دقیقه از شنبه</td><td>{r['week_reports']} گزارش · {r['week_minutes']} دقیقه</td>"
        f"<td>{esc(r['counselor_name'] or 'بدون تخصیص')}</td>"
        f"<td><div class='actions' style='margin:0'>"
        f"<a class='btn' href='/admin/student/{r['id']}'>مشاهده پرونده</a>"
        f"<a class='btn primary' href='/admin/student/{r['id']}/reports'>گزارش‌ها و تخصیص مشاور</a>"
        f"</div></td></tr>"
        for r in rows
    )

    body = (
        "<h1>پرونده دانش‌آموزان</h1>"
        "<p><a class='btn primary' href='/admin/student-accounts'>ثبت دانش‌آموز با کد مستقل</a></p>"
        "<p class='muted'>برای تخصیص دانش‌آموز به مشاور، از گزینه «گزارش‌ها و تخصیص مشاور» در ردیف همان دانش‌آموز استفاده کنید.</p>"
        "<p><a href='/admin/students'>همهٔ پرونده‌ها</a> · "
        "<a href='/admin/students?unassigned=true'>پرونده‌های بدون مشاور</a> · <a href='/admin/students?missing_reports=true'>بدون گزارش اپ در هفت روز اخیر</a></p>"
        "<table><tr><th>ID</th><th>نام</th><th>پایه</th><th>رشته</th>"
        "<th>شهر</th><th>تلفن</th><th>منبع جذب</th><th>از شنبه تا امروز (تهران)</th><th>هفت روز اخیر اپ (تهران)</th><th>مشاور فعال</th><th>عملیات</th></tr>"
        + (trs or "<tr><td colspan='11'>پرونده‌ای در این نما وجود ندارد.</td></tr>")
        + "</table>"
    )
    return page("دانش‌آموزان", body)


@app.get("/admin/student-accounts", response_class=HTMLResponse)
def student_accounts(req: Request):
    if (g := guard(req)):
        return g
    csrf = req.session.setdefault("student_account_csrf", secrets.token_urlsafe(24))
    return page("ثبت حساب مستقل", f"""
    <h1>ثبت حساب مستقل Apex360</h1>
    <form method="post">
      <input type="hidden" name="csrf" value="{esc(csrf)}">
      <label>نام<input name="first_name" maxlength="80" required></label>
      <label>نام خانوادگی<input name="last_name" maxlength="80" required></label>
      <label>پایه<input name="grade" maxlength="25" required></label>
      <label>رشته<input name="track" maxlength="50"></label>
      <button>ثبت دانش‌آموز و صدور کد</button>
    </form>""")


def _check_student_account_token(req, csrf):
    expected = req.session.get("student_account_csrf")
    if not expected or not secrets.compare_digest(expected.encode(), csrf.encode()):
        raise HTTPException(403, "invalid_form_token")


def _issued_student_account(result):
    if result is None:
        raise HTTPException(404, "student_unavailable")
    student_id, code, temporary = result
    return page("کد و رمز موقت", f"""
    <h1>فعال‌سازی حساب دانش‌آموز</h1>
    <p>کد دانش‌آموزی <bdi>{esc(code)}</bdi></p>
    <p>رمز موقت <bdi>{esc(temporary)}</bdi></p>
    <p>رمز موقت فقط در این پاسخ نمایش داده می‌شود و ۲۴ ساعت اعتبار دارد. آن را پس از احراز هویت،
    در اختیار خود دانش‌آموز یا سرپرست مجاز قرار دهید. دانش‌آموز در اولین ورود رمز تازه انتخاب می‌کند.</p>
    <a class="btn" href="/admin/student/{student_id}/reports">پرونده و تخصیص مشاور</a>""")


@app.post("/admin/student-accounts", response_class=HTMLResponse)
def create_student_account(req: Request, csrf: str = Form(..., max_length=128),
                           first_name: str = Form(..., max_length=80),
                           last_name: str = Form(..., max_length=80),
                           grade: str = Form(..., max_length=25), track: str = Form("", max_length=50)):
    if (g := guard(req)):
        return g
    _check_student_account_token(req, csrf)
    fields = tuple(value.strip() for value in (first_name, last_name, grade))
    if not all(fields):
        raise HTTPException(422, "student_fields_required")
    # Consume this form so a browser resubmit does not create another student.
    req.session.pop("student_account_csrf", None)
    try:
        issued = student_credentials.issue(
            None, new_student=(*fields, track.strip()), enrollment_key=hashlib.sha256(csrf.encode()).hexdigest(),
        )
    except student_credentials.DuplicateEnrollment:
        raise HTTPException(409, "registration_already_submitted")
    return _issued_student_account(issued)



@app.post("/admin/student/{student_id}/curriculum")
def update_curriculum(req: Request, student_id:int, csrf:str=Form(...,max_length=128),
                      grade:str=Form(...,max_length=25), track:str=Form("",max_length=50),
                      revision:str=Form(...,max_length=64)):
    if (g := guard(req)):
        return g
    _check_student_account_token(req, csrf)
    if not grade.strip():
        raise HTTPException(422,"grade_required")
    with closing(db.conn()) as c, c:
        c.execute("BEGIN IMMEDIATE")
        row=c.execute("SELECT grade,track FROM students WHERE id=? AND registered=1",(student_id,)).fetchone()
        if not row:
            raise HTTPException(404,"student_unavailable")
        if not secrets.compare_digest(_profile_revision(student_id,row).encode(), revision.encode()):
            raise HTTPException(409,"profile_changed_reload")
        before=[row["grade"],row["track"]]
        after=[grade.strip(),track.strip()]
        if before!=after:
            c.execute("UPDATE students SET grade=?,track=? WHERE id=?",(*after,student_id))
            c.execute("""INSERT INTO audit_logs(actor_type,action,entity_type,entity_id,old_value,new_value)
                         VALUES ('admin','curriculum_change','student',?,?,?)""",
                      (str(student_id),json.dumps(before),json.dumps(after)))
    return RedirectResponse(f"/admin/student/{student_id}/reports",status_code=303)


def _profile_revision(student_id, row):
    return hashlib.sha256(json.dumps([student_id,row["grade"],row["track"]]).encode()).hexdigest()


@app.post("/admin/student/{student_id}/credentials", response_class=HTMLResponse)
def issue_student_password(req: Request, student_id: int, csrf: str = Form(..., max_length=128)):
    if (g := guard(req)):
        return g
    _check_student_account_token(req, csrf)
    return _issued_student_account(student_credentials.issue(student_id))


@app.post("/admin/student/{student_id}/service-access")
def student_service_access(req: Request, student_id: int, csrf: str = Form(..., max_length=128),
                           plan_code: str = Form(...), days: int = Form(..., ge=1, le=365)):
    if (g := guard(req)):
        return g
    _check_student_account_token(req, csrf)
    if plan_code not in {"Core", "Pro", "Elite"}:
        raise HTTPException(422, "invalid_service_plan")
    if not db.get_student(student_id):
        raise HTTPException(404, "student_unavailable")
    db.grant_access(student_id, days, plan_code=plan_code, actor="admin", note="Apex360 center panel")
    return RedirectResponse(f"/admin/student/{student_id}/reports", status_code=303)


@app.get("/admin/student/{sid}", response_class=HTMLResponse)
def student(req: Request, sid: int):
    if (g := guard(req)):
        return g

    s = db.get_student(sid)
    if not s:
        return page("یافت نشد", "<div class='err'>دانش‌آموز یافت نشد.</div>")

    snap = db.student_snapshot(sid)

    mastery = "".join(
        f"<tr><td>{esc(x['subject'])}</td>"
        f"<td>{esc(x['chapter'])}</td><td>{esc(x['topic'])}</td>"
        f"<td>{round(x['mastery_score']*100)}٪</td>"
        f"<td>{x['attempts']}</td></tr>"
        for x in snap["mastery"]
    )

    psych_rows = ""
    for p in snap["psych"]:
        psych_rows += (
            f"<tr><td>{esc(p['domain'])}</td>"
            f"<td>{esc(p['score'])}</td><td>{esc(p['level'])}</td>"
            f"<td>{esc(p['created_at'])}</td></tr>"
        )
    psych_table = (
        "<h2>نتایج غربالگری روان‌شناختی</h2>"
        "<p class='muted'>این جدول نتیجه غربالگری است و جایگزین تشخیص یا مصاحبه تخصصی نیست.</p>"
        "<table><tr><th>ابزار</th><th>امتیاز</th><th>سطح</th><th>تاریخ</th></tr>"
        + psych_rows + "</table>"
        if psych_rows else "<h2>نتایج غربالگری روان‌شناختی</h2><p>هنوز نتیجه‌ای ثبت نشده است.</p>"
    )
    access = db.get_student_access(sid)
    psych_gate = None
    if access and access["status"] == "active":
        psych_gate = psych_access.prepare(sid, access["id"], "")
    psych_status = "فعال و استفاده‌نشده" if psych_gate and psych_gate["allowed"] and psych_gate["reason"] == "available" else (
        "ارزیابی نیمه‌تمام" if psych_gate and psych_gate["reason"] == "resume" else (
            "نوبت مصرف‌شده" if psych_gate and psych_gate["reason"] == "limit_reached" else "بدون دسترسی فعال"
        )
    )
    psych_access_id = int(access["id"]) if access and access["status"] == "active" else 0
    body = f"""
    <h1>{esc(s['first_name'])} {esc(s['last_name'])}</h1>
    <div class="actions">
      <a class="btn primary" href="/admin/student/{sid}/reports">گزارش‌ها و تخصیص مشاور</a>
      <a class="btn" href="/admin/students">بازگشت به فهرست دانش‌آموزان</a>
    </div>
    <p>پایه: {esc(s['grade'])} | رشته: {esc(s['track'])} |
       شهر: {esc(s['city'])} | تلفن: {esc(s['phone'])}</p>
    <p>منبع جذب: {esc(s['referral_source'])} | امتیاز: {s['points']}</p>
    <h2>تسلط در مباحث</h2>
    <table><tr><th>درس</th><th>فصل</th><th>مبحث</th><th>تسلط</th><th>تلاش</th></tr>
    {mastery}</table>
    {psych_table}
    <h2>کنترل ارزیابی روان‌شناختی</h2>
    <div class="card">
      <p><b>وضعیت نوبت فعلی:</b> {esc(psych_status)}</p>
      <p class="muted">فعال‌سازی ارزیابی مجدد، نتیجه‌های قبلی را حذف نمی‌کند و تاریخچه در پرونده باقی می‌ماند.</p>
      {("<form method='post' action='/admin/student/"+str(sid)+"/psych/reassessment'><input type='hidden' name='access_id' value='"+str(psych_access_id)+"'><button>🔄 فعال‌سازی یک نوبت ارزیابی مجدد</button></form>" if psych_access_id else "<p class='warn'>برای فعال‌سازی ارزیابی مجدد، ابتدا باید دسترسی خدمات تخصصی فعال باشد.</p>")}
    </div>
    <p>تعداد ارزیابی‌ها: {len(snap['assessments'])} |
       روان‌شناختی: {len(snap['psych'])} |
       مهارت یادگیری: {len(snap['learning'])}</p>
    """
    return page("پرونده دانش‌آموز", body)


@app.post("/admin/student/{student_id}/psych/reassessment")
def psych_reassessment(req: Request, student_id: int, access_id: int = Form(0)):
    if (g := guard(req)):
        return g
    ok = psych_access.grant_reassessment(
        student_id,
        access_id=access_id or None,
        actor="admin",
        note="فعال‌سازی دستی یک نوبت ارزیابی مجدد از پنل"
    )
    if not ok:
        return page("خطا", "<div class='err'>دسترسی فعال برای این دانش‌آموز پیدا نشد.</div>")
    return RedirectResponse(f"/admin/student/{student_id}", status_code=303)


@app.get("/admin/psychology", response_class=HTMLResponse)
def psychology_dashboard(req: Request):
    if (g := guard(req)):
        return g

    c = db.conn()
    rows = c.execute(
        """SELECT s.id,s.first_name,s.last_name,s.grade,s.track,
                  a.id access_id,a.plan_code,a.expires_at,
                  e.used_attempts,e.max_attempts,e.status entitlement_status
           FROM students s
           LEFT JOIN student_access a
             ON a.id=(SELECT a2.id FROM student_access a2
                      WHERE a2.student_id=s.id AND a2.status='active'
                        AND (a2.expires_at IS NULL OR a2.expires_at > CURRENT_TIMESTAMP)
                      ORDER BY a2.expires_at DESC,a2.id DESC LIMIT 1)
           LEFT JOIN psych_entitlements e
             ON e.id=(SELECT e2.id FROM psych_entitlements e2
                      WHERE e2.student_id=s.id AND e2.access_id=a.id
                      LIMIT 1)
           WHERE s.registered=1
           ORDER BY s.id DESC
           LIMIT 500"""
    ).fetchall()
    open_followups = c.execute(
        """SELECT COUNT(*) n FROM followups
           WHERE status='open' AND followup_type='psych_safety'"""
    ).fetchone()["n"]
    c.close()

    trs=[]
    for r in rows:
        if not r["access_id"]:
            status="بدون دسترسی"
        elif not r["entitlement_status"]:
            status="نوبت آماده"
        elif r["used_attempts"] < r["max_attempts"]:
            status="نوبت آماده"
        else:
            status="مصرف‌شده"
        trs.append(
            f"<tr><td><a href='/admin/student/{r['id']}'>{r['id']}</a></td>"
            f"<td>{esc(r['first_name'])} {esc(r['last_name'])}</td>"
            f"<td>{esc(r['grade'])} {esc(r['track'])}</td>"
            f"<td>{esc(status)}</td><td>{esc(r['expires_at'])}</td>"
            f"<td>{r['used_attempts'] or 0}/{r['max_attempts'] or 1}</td>"
            f"<td><a class='btn' href='/admin/student/{r['id']}'>پرونده</a></td></tr>"
        )
    body=f"""
    <h1>🧠 کنترل ارزیابی روان‌شناختی</h1>
    <div class="grid">
      <div class="card">پرونده‌های بررسی‌شده<div class="n">{len(rows)}</div></div>
      <div class="card">پیگیری‌های ایمنی باز<div class="n">{open_followups}</div></div>
    </div>
    <div class="warn">
      نتیجه‌ها فقط برای غربالگری و پیگیری تخصصی هستند؛ این پنل نیز تشخیص پزشکی/روان‌شناختی صادر نمی‌کند.
    </div>
    <h2>وضعیت نوبت‌ها</h2>
    <table><tr><th>ID</th><th>دانش‌آموز</th><th>پایه/رشته</th><th>وضعیت</th><th>انقضای دسترسی</th><th>مصرف</th><th>عملیات</th></tr>
    {''.join(trs) or '<tr><td colspan="7">داده‌ای وجود ندارد.</td></tr>'}</table>
    """
    return page("ارزیابی روان‌شناختی", body)


@app.get("/admin/questions", response_class=HTMLResponse)
def questions(req: Request):
    if (g := guard(req)):
        return g

    rows = db.list_questions()

    trs = "".join(
        f"<tr><td>{r['id']}</td><td>{esc(r['grade'])}</td>"
        f"<td>{esc(r['track'])}</td><td>{esc(r['subject'])}</td>"
        f"<td>{esc(r['chapter'])}</td><td>{esc(r['topic'])}</td>"
        f"<td>{esc(r['difficulty'])}</td><td>{esc(r['source'])}</td></tr>"
        for r in rows
    )

    body = (
        f"<h1>بانک سؤال</h1><p>تعداد: {len(rows)}</p>"
        "<table><tr><th>ID</th><th>پایه</th><th>رشته</th><th>درس</th>"
        "<th>فصل</th><th>مبحث</th><th>سطح</th><th>منبع</th></tr>"
        + trs + "</table>"
    )
    return page("بانک سؤال", body)


@app.get("/admin/question/new", response_class=HTMLResponse)
def qnew(req: Request):
    if (g := guard(req)):
        return g

    body = """
    <h1>افزودن سؤال</h1>
    <form method="post">
      <input name="grade" placeholder="پایه" required>
      <input name="track" placeholder="رشته">
      <input name="subject" placeholder="درس" required>
      <input name="book" placeholder="کتاب">
      <input name="chapter" placeholder="فصل">
      <input name="topic" placeholder="مبحث">
      <input name="subtopic" placeholder="زیرمبحث">
      <input name="difficulty" value="متوسط" placeholder="سطح">
      <textarea name="question" placeholder="متن سؤال" required></textarea>
      <input name="option_a" placeholder="گزینه A" required>
      <input name="option_b" placeholder="گزینه B" required>
      <input name="option_c" placeholder="گزینه C" required>
      <input name="option_d" placeholder="گزینه D" required>
      <input name="correct_option" placeholder="پاسخ صحیح: A/B/C/D یا 1/2/3/4" required>
      <textarea name="explanation" placeholder="پاسخ تشریحی/نکته آموزشی"></textarea>
      <input name="source" placeholder="منبع">
      <input name="source_type" value="original" placeholder="نوع منبع">
      <input name="source_year" placeholder="سال">
      <button type="submit">ثبت سؤال</button>
    </form>
    """
    return page("افزودن سؤال", body)


@app.post("/admin/question/new")
async def qnew_post(req: Request):
    if (g := guard(req)):
        return g

    form = dict(await req.form())
    try:
        added = db.insert_question(form)
        if not added:
            return page("سؤال تکراری", "<div class='warn'><h2>این سؤال قبلاً در بانک وجود دارد.</h2><a class='btn' href='/admin/questions'>بانک سؤال</a></div>")
        return RedirectResponse("/admin/questions", status_code=303)
    except Exception as e:
        return page(
            "خطای ثبت سؤال",
            f"<div class='err'><h2>ثبت سؤال انجام نشد.</h2>"
            f"<pre class='code'>{esc(e)}</pre></div>",
        )


# ---------- CSV ----------

CANONICAL_FIELDS = [
    "grade", "track", "subject", "book", "chapter", "topic", "subtopic",
    "difficulty", "question", "option_a", "option_b", "option_c", "option_d",
    "correct_option", "explanation", "source", "source_type", "source_year",
]

PERSIAN_FIELDS = [
    "پایه", "رشته", "درس", "کتاب", "فصل", "مبحث", "زیرمبحث", "سطح",
    "متن سوال", "گزینه 1", "گزینه 2", "گزینه 3", "گزینه 4", "پاسخ",
    "توضیح", "منبع", "نوع منبع", "سال",
]

ALIASES = {
    "grade": ["grade", "پایه", "پايه"],
    "track": ["track", "رشته"],
    "subject": ["subject", "درس"],
    "book": ["book", "کتاب"],
    "chapter": ["chapter", "فصل"],
    "topic": ["topic", "مبحث"],
    "subtopic": ["subtopic", "زیرمبحث", "زيرمبحث"],
    "difficulty": ["difficulty", "سطح"],
    "question": ["question", "سؤال", "سوال", "متن سوال", "متن سؤال"],
    "option_a": ["option_a", "گزینه a", "گزينه a", "گزینه 1", "گزينه 1"],
    "option_b": ["option_b", "گزینه b", "گزينه b", "گزینه 2", "گزينه 2"],
    "option_c": ["option_c", "گزینه c", "گزينه c", "گزینه 3", "گزينه 3"],
    "option_d": ["option_d", "گزینه d", "گزينه d", "گزینه 4", "گزينه 4"],
    "correct_option": [
        "correct_option", "correct", "answer", "پاسخ", "پاسخ صحیح",
        "گزینه صحیح", "correct option"
    ],
    "explanation": ["explanation", "توضیح", "پاسخ تشریحی", "پاسخ تشریحی/نکته آموزشی"],
    "source": ["source", "منبع"],
    "source_type": ["source_type", "نوع منبع"],
    "source_year": ["source_year", "سال", "سال منبع"],
}


def norm_header(s):
    s = str(s or "").strip().lower()
    s = s.replace("\ufeff", "")
    s = s.replace("ي", "ی").replace("ك", "ک")
    s = " ".join(s.split())
    return s


def normalize_row(raw):
    normalized_headers = {norm_header(k): k for k in raw.keys() if k is not None}
    out = {}

    for canonical, candidates in ALIASES.items():
        value = ""
        for candidate in candidates:
            real_key = normalized_headers.get(norm_header(candidate))
            if real_key is not None:
                value = raw.get(real_key, "")
                break
        out[canonical] = str(value or "").strip()

    # Normalize answer: A/B/C/D or 1/2/3/4 -> A/B/C/D
    ans = out["correct_option"].strip().upper()
    ans_map = {
        "۱": "A", "1": "A", "A": "A",
        "۲": "B", "2": "B", "B": "B",
        "۳": "C", "3": "C", "C": "C",
        "۴": "D", "4": "D", "D": "D",
    }
    out["correct_option"] = ans_map.get(ans, ans)

    if not out["difficulty"]:
        out["difficulty"] = "متوسط"
    if not out["source_type"]:
        out["source_type"] = "original"

    return out


def existing_question(question, grade, subject):
    """
    Check only for an exact duplicate in the existing questions table.
    Never deletes or overwrites anything.
    """
    if not question:
        return False

    try:
        c = db.conn()
        row = c.execute(
            "SELECT id FROM questions "
            "WHERE question = ? AND COALESCE(grade,'') = ? "
            "AND COALESCE(subject,'') = ? LIMIT 1",
            (question, grade or "", subject or ""),
        ).fetchone()
        c.close()
        return row is not None
    except Exception:
        # If the installed DB schema differs, do not block a valid import.
        return False


def validate_row(r):
    missing = []
    for key, label in [
        ("grade", "پایه"),
        ("subject", "درس"),
        ("question", "متن سؤال"),
        ("option_a", "گزینه 1"),
        ("option_b", "گزینه 2"),
        ("option_c", "گزینه 3"),
        ("option_d", "گزینه 4"),
        ("correct_option", "پاسخ"),
    ]:
        if not r.get(key):
            missing.append(label)

    if r.get("correct_option") not in {"A", "B", "C", "D"}:
        missing.append("پاسخ باید A/B/C/D یا 1/2/3/4 باشد")

    return missing


@app.get("/admin/csv-template")
def csv_template(req: Request):
    if (g := guard(req)):
        return g

    sample = {
        "پایه": "ششم",
        "رشته": "عمومی",
        "درس": "ریاضی",
        "کتاب": "ریاضی ششم",
        "فصل": "عدد و الگو",
        "مبحث": "الگوهای عددی",
        "زیرمبحث": "",
        "سطح": "متوسط",
        "متن سوال": "عدد بعدی در الگوی 2، 5، 8، ... کدام است؟",
        "گزینه 1": "11",
        "گزینه 2": "10",
        "گزینه 3": "12",
        "گزینه 4": "13",
        "پاسخ": "1",
        "توضیح": "هر بار 3 واحد اضافه می‌شود.",
        "منبع": "تألیفی",
        "نوع منبع": "original",
        "سال": "",
    }

    buf = io.StringIO()
    writer = csv.DictWriter(
        buf,
        fieldnames=PERSIAN_FIELDS,
        extrasaction="ignore",
    )
    writer.writeheader()
    writer.writerow(sample)

    data = buf.getvalue().encode("utf-8-sig")
    return StreamingResponse(
        io.BytesIO(data),
        media_type="text/csv; charset=utf-8",
        headers={
            "Content-Disposition": 'attachment; filename="taranom_question_template.csv"'
        },
    )


@app.get("/admin/import", response_class=HTMLResponse)
def import_page(req: Request):
    if (g := guard(req)):
        return g

    body = """
    <h1>ورود گروهی سؤال از CSV</h1>

    <div class="ok">
      <b>امن برای اطلاعات قبلی:</b>
      این بخش فقط سؤال‌های جدید را اضافه می‌کند و دانش‌آموزان،
      نتایج و سؤال‌های قبلی را حذف یا جایگزین نمی‌کند.
    </div>

    <div class="actions">
      <a class="btn primary" href="/admin/csv-template">دانلود قالب CSV</a>
      <a class="btn" href="/admin/questions">مشاهده بانک سؤال</a>
    </div>

    <h3>هر دو نوع فایل پذیرفته می‌شود</h3>
    <p class="muted">
      قالب فعلی سیستم با ستون‌های انگلیسی و قالب جدید فارسیِ کامل.
      فایل Excel را بهتر است با گزینه CSV UTF-8 ذخیره کنید.
    </p>

    <div class="code">
grade,track,subject,book,chapter,topic,subtopic,difficulty,question,option_a,option_b,option_c,option_d,correct_option,explanation,source,source_type,source_year
    </div>

    <p>یا قالب فارسی:</p>
    <div class="code">
پایه,رشته,درس,کتاب,فصل,مبحث,زیرمبحث,سطح,متن سوال,گزینه 1,گزینه 2,گزینه 3,گزینه 4,پاسخ,توضیح,منبع,نوع منبع,سال
    </div>

    <form method="post" enctype="multipart/form-data">
      <input type="file" name="file" accept=".csv,text/csv" required>
      <button type="submit">شروع ورود سؤال‌ها</button>
    </form>
    """
    return page("ورود CSV", body)


@app.post("/admin/import")
async def import_csv(req: Request, file: UploadFile = File(...)):
    if (g := guard(req)):
        return g

    raw = await file.read()

    if not raw:
        return page(
            "خطای CSV",
            "<div class='err'>فایل خالی است.</div>",
        )

    # UTF-8 BOM, UTF-8 and common Windows Persian encodings.
    text = None
    for enc in ("utf-8-sig", "utf-8", "cp1256", "cp1252"):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue

    if text is None:
        return page(
            "خطای CSV",
            "<div class='err'>Encoding فایل قابل تشخیص نیست. "
            "فایل را به صورت CSV UTF-8 ذخیره کنید.</div>",
        )

    try:
        reader = csv.DictReader(io.StringIO(text))
        headers = [norm_header(x) for x in (reader.fieldnames or [])]

        required_any = [
            ("grade", ["grade", "پایه"]),
            ("subject", ["subject", "درس"]),
            ("question", ["question", "سوال", "سؤال", "متن سوال", "متن سؤال"]),
        ]

        missing_core = []
        for name, aliases in required_any:
            if not any(norm_header(a) in headers for a in aliases):
                missing_core.append(name)

        if missing_core:
            return page(
                "خطای ساختار CSV",
                f"""
                <div class="err">
                <h2>ستون‌های اصلی پیدا نشدند.</h2>
                <p>ستون‌های مشکل‌دار: {esc(", ".join(missing_core))}</p>
                <p>از دکمه «دانلود قالب CSV» در همین صفحه استفاده کنید.</p>
                </div>
                """,
            )

        added = 0
        duplicate = 0
        invalid = 0
        errors = []
        seen_in_file = set()

        for line_no, raw_row in enumerate(reader, start=2):
            r = normalize_row(raw_row)

            problems = validate_row(r)
            if problems:
                invalid += 1
                if len(errors) < 20:
                    errors.append(
                        f"ردیف {line_no}: " + "، ".join(problems)
                    )
                continue

            key = (
                r["grade"],
                r["track"],
                r["subject"],
                r["question"],
            )

            if key in seen_in_file:
                duplicate += 1
                continue

            seen_in_file.add(key)

            if existing_question(
                r["question"], r["grade"], r["subject"]
            ):
                duplicate += 1
                continue

            try:
                db.insert_question(r)
                added += 1
            except Exception as e:
                invalid += 1
                if len(errors) < 20:
                    errors.append(
                        f"ردیف {line_no}: خطای دیتابیس: {e}"
                    )

        error_html = ""
        if errors:
            error_html = (
                "<h3>نمونه خطاها</h3><ul>"
                + "".join(f"<li>{esc(x)}</li>" for x in errors)
                + "</ul>"
            )

        return page(
            "نتیجه ورود CSV",
            f"""
            <h1>نتیجه ورود CSV</h1>
            <div class="ok"><b>{added}</b> سؤال جدید اضافه شد.</div>
            <div class="warn">تکراری/قبلی: <b>{duplicate}</b></div>
            <div class="err">ردیف دارای خطا: <b>{invalid}</b></div>
            {error_html}
            <div class="actions">
              <a class="btn primary" href="/admin/questions">مشاهده بانک سؤال</a>
              <a class="btn" href="/admin/import">ورود فایل دیگر</a>
            </div>
            """,
        )

    except Exception as e:
        return page(
            "خطای ورود CSV",
            f"""
            <div class="err">
              <h2>فایل پردازش نشد.</h2>
              <pre class="code">{esc(e)}</pre>
              <a class="btn" href="/admin/import">بازگشت</a>
            </div>
            """,
        )


@app.get("/admin/questions/cleanup", response_class=HTMLResponse)
def cleanup_questions(req: Request):
    if (g := guard(req)):
        return g
    deleted = db.remove_duplicate_questions()
    return page("قرنطینه بانک", f"<h1>قرنطینه انجام شد</h1><div class='ok'><b>{deleted}</b> سؤال تکراری از حالت فعال خارج شد؛ هیچ رکوردی حذف نشد.</div><a class='btn' href='/admin/questions'>بازگشت به بانک سؤال</a>")

@app.get("/admin/questions/report", response_class=HTMLResponse)
def question_report(req: Request):
    if (g := guard(req)):
        return g
    c=db.conn()
    rows=c.execute("SELECT grade,COALESCE(track,'') track,subject,COALESCE(chapter,'') chapter,COALESCE(topic,'') topic,COALESCE(difficulty,'') difficulty,COUNT(*) n FROM questions WHERE active=1 GROUP BY grade,track,subject,chapter,topic,difficulty ORDER BY grade,track,subject,chapter,topic,difficulty").fetchall()
    c.close()
    audit=db.question_coverage_audit(1000)
    topic_audit=db.question_topic_coverage_audit(10)
    quality=db.question_quality_distribution()
    quality_audit=db.question_quality_audit()
    trs="".join(f"<tr><td>{esc(r['grade'])}</td><td>{esc(r['track'])}</td><td>{esc(r['subject'])}</td><td>{esc(r['chapter'])}</td><td>{esc(r['topic'])}</td><td>{esc(r['difficulty'])}</td><td>{r['n']}</td></tr>" for r in rows)
    qrows="".join(f"<tr><td>{k}</td><td>{quality['correct'].get(k,0)}</td><td>{quality['correct_pct'].get(k,0)}٪</td></tr>" for k in ("A","B","C","D"))
    drows="".join(f"<tr><td>{esc(k)}</td><td>{v}</td><td>{round(v/max(quality['total'],1)*100,1)}٪</td></tr>" for k,v in quality["difficulty"].items())
    gaps="".join(f"<tr><td>{esc(g['grade'])}</td><td>{esc(g['track'])}</td><td>{esc(g['subject'])}</td><td>{g['count']}</td><td>{g['needed']}</td></tr>" for g in audit["gaps"])
    summary=f"<p><b>هدف: حداقل ۱۰۰۰ سؤال فعال برای هر درس در هر پایه/رشته:</b> {audit['covered']} از {audit['expected']} ({audit['coverage_pct']}٪) به حد نصاب رسیده‌اند.</p>"
    coverage_rows="".join(f"<tr><td>{esc(g['grade'])}</td><td>{esc(g['track'])}</td><td>{esc(g['subject'])}</td><td>{g['count']}</td><td>{g['needed']}</td><td>کمبود</td></tr>" for g in audit["gaps"])
    c2=db.conn()
    all_counts=c2.execute("SELECT grade,COALESCE(track,'') track,subject,COUNT(*) n FROM questions WHERE active=1 GROUP BY grade,COALESCE(track,''),subject ORDER BY grade,track,subject").fetchall()
    c2.close()
    count_map={(str(r["grade"]),str(r["track"]),str(r["subject"])):int(r["n"]) for r in all_counts}
    import json
    catalog_path=db.PROJECT_ROOT / "data" / "question_bank_catalog.json"
    with catalog_path.open(encoding="utf-8") as fh:
        report_catalog=json.load(fh)
    all_rows=[]
    for grade, tracks in report_catalog.items():
        track_items=[("",tracks)] if isinstance(tracks,list) else list(tracks.items())
        for track, subjects in track_items:
            for subject in subjects:
                n=count_map.get((str(grade),str(track),str(subject)),0)
                status="کامل" if n>=1000 else "کمبود"
                all_rows.append(f"<tr><td>{esc(grade)}</td><td>{esc(track)}</td><td>{esc(subject)}</td><td>{n}</td><td>{max(0,1000-n)}</td><td>{status}</td></tr>")
    gap_table="<h2>آمار همه درس‌ها و رشته‌ها (هدف ۱۰۰۰ سؤال فعال برای هر درس)</h2><table><tr><th>پایه</th><th>رشته</th><th>درس</th><th>موجود</th><th>کمبود تا ۱۰۰۰</th><th>وضعیت</th></tr>"+"".join(all_rows)+"</table>"
    topic_gaps="".join(f"<tr><td>{esc(g['grade'])}</td><td>{esc(g['track'])}</td><td>{esc(g['subject'])}</td><td>{esc(g['chapter'])}</td><td>{esc(g['topic'])}</td><td>{g['count']}</td><td>{g['needed']}</td></tr>" for g in topic_audit["gaps"][:300])
    topic_table="<h2>مباحث کمتر از ۱۰ سؤال فعال</h2><p class='muted'>این گزارش فقط وضعیت بانک را می‌سنجد و هیچ رکوردی را حذف یا غیرفعال نمی‌کند.</p><table><tr><th>پایه</th><th>رشته</th><th>درس</th><th>فصل</th><th>مبحث</th><th>موجود</th><th>نیاز</th></tr>"+(topic_gaps if topic_gaps else "<tr><td colspan='7'>مبحثی با کمتر از ۱۰ سؤال فعال پیدا نشد.</td></tr>")+"</table>"
    quality_html="<h2>کنترل کیفیت بانک</h2><div class='grid'><div class='card'>کل سؤالات فعال<div class='n'>"+str(quality["total"])+"</div></div><div class='card'>سؤالات نیازمند بررسی<div class='n'>"+str(quality_audit["bad_total"])+"</div><div class='muted'>کیفیت فعلی: "+str(quality_audit["quality_pct"])+"٪</div></div></div><div class='grid'><div class='card'><h3>توزیع پاسخ صحیح</h3><table><tr><th>گزینه</th><th>تعداد</th><th>درصد</th></tr>"+qrows+"</table></div><div class='card'><h3>توزیع سطح دشواری</h3><table><tr><th>سطح</th><th>تعداد</th><th>درصد</th></tr>"+drows+"</table></div></div>"
    issues_html="<p class='muted'>این حسابرسی فقط گزارش می‌دهد و هیچ سؤالی را حذف یا غیرفعال نمی‌کند.</p><table><tr><th>نوع ایراد</th><th>تعداد</th></tr>"+"" .join(f"<tr><td>{esc(k)}</td><td>{v}</td></tr>" for k,v in quality_audit["issue_counts"].items())+"</table>" if quality_audit["issue_counts"] else "<p class='ok'>ایراد کیفیتی فعال شناسایی نشد.</p>"
    body="<h1>گزارش پوشش بانک سؤال</h1>"+summary+quality_html+issues_html+gap_table+"<h2>جزئیات فصل/مبحث</h2><table><tr><th>پایه</th><th>رشته</th><th>درس</th><th>فصل</th><th>مبحث</th><th>سطح</th><th>تعداد</th></tr>"+trs+"</table>"
    return page("گزارش پوشش", body)

@app.get("/admin/requests", response_class=HTMLResponse)
def requests(req: Request):
    if (g := guard(req)):
        return g

    c = db.conn()
    rows = c.execute(
        """
        SELECT cr.*,s.first_name,s.last_name
        FROM counseling_requests cr
        JOIN students s ON s.id=cr.student_id
        ORDER BY cr.id DESC LIMIT 500
        """
    ).fetchall()
    c.close()

    trs = "".join(
        f"<tr><td>{r['id']}</td>"
        f"<td>{esc(r['first_name'])} {esc(r['last_name'])}</td>"
        f"<td>{esc(r['request_type'])}</td>"
        f"<td>{esc(r['status'])}</td>"
        f"<td>{esc(r['created_at'])}</td></tr>"
        for r in rows
    )

    body = (
        "<h1>درخواست‌های مشاوره</h1>"
        "<table><tr><th>ID</th><th>دانش‌آموز</th><th>نوع</th>"
        "<th>وضعیت</th><th>تاریخ</th></tr>"
        + trs
        + "</table>"
    )
    return page("درخواست‌ها", body)


# ---------- Daily reports / counselor control ----------
@app.get("/admin/daily-reports", response_class=HTMLResponse)
def daily_reports_dashboard(req: Request):
    if (g := guard(req)):
        return g
    c = db.conn()
    today = __import__("datetime").date.today().isoformat()
    total = c.execute("SELECT COUNT(*) n FROM students WHERE registered=1").fetchone()["n"]
    today_reports = c.execute("SELECT COUNT(*) n FROM daily_reports WHERE report_date=?", (today,)).fetchone()["n"]
    status_rows = c.execute("SELECT status,COUNT(*) n FROM student_progress WHERE report_date=(SELECT MAX(report_date) FROM student_progress) GROUP BY status").fetchall()
    flags = c.execute("""SELECT f.*,s.first_name,s.last_name,s.grade,s.track
                         FROM ai_flags f JOIN students s ON s.id=f.student_id
                         WHERE f.status='open' ORDER BY CASE f.severity WHEN 'urgent_review' THEN 1 WHEN 'followup' THEN 2 ELSE 3 END,f.id DESC LIMIT 100""").fetchall()
    overdue = c.execute("""SELECT fu.*,s.first_name,s.last_name
                           FROM followups fu JOIN students s ON s.id=fu.student_id
                           WHERE fu.status='open' ORDER BY fu.id DESC LIMIT 100""").fetchall()
    c.close()
    status_map={r["status"]:r["n"] for r in status_rows}
    flag_rows="".join(
        f"<tr><td>{r['first_name']} {r['last_name']}</td><td>{esc(r['grade'])} {esc(r['track'])}</td>"
        f"<td>{esc(r['severity'])}</td><td>{esc(r['reason'])}</td><td>{esc(r['created_at'])}</td></tr>" for r in flags
    )
    follow_rows="".join(
        f"<tr><td>{r['first_name']} {r['last_name']}</td><td>{esc(r['followup_type'])}</td>"
        f"<td>{esc(r['priority'])}</td><td>{esc(r['status'])}</td><td>{esc(r['created_at'])}</td></tr>" for r in overdue
    )
    body=f"""
    <h1>🌙 گزارش‌های روزانه و پیگیری مشاور</h1>
    <div class="grid">
      <div class="card">دانش‌آموز فعال<div class="n">{total}</div></div>
      <div class="card">گزارش امروز<div class="n">{today_reports}</div></div>
      <div class="card">🟢 مناسب<div class="n">{status_map.get('normal',0)}</div></div>
      <div class="card">🟡 توجه<div class="n">{status_map.get('attention',0)}</div></div>
      <div class="card">🟠 پیگیری<div class="n">{status_map.get('followup',0)}</div></div>
      <div class="card">🔴 بررسی سریع<div class="n">{status_map.get('urgent_review',0)}</div></div>
    </div>
    <div class="actions">
      <a class="btn" href="/admin">داشبورد اصلی</a>
      <a class="btn" href="/admin/daily-reports">به‌روزرسانی</a>
    </div>
    <h2>🚩 موارد نیازمند توجه</h2>
    <table><tr><th>دانش‌آموز</th><th>پایه/رشته</th><th>شدت</th><th>دلیل</th><th>تاریخ</th></tr>
    {flag_rows if flag_rows else '<tr><td colspan="5">مورد باز ثبت نشده است.</td></tr>'}</table>
    <h2>📋 پیگیری‌های باز</h2>
    <table><tr><th>دانش‌آموز</th><th>نوع</th><th>اولویت</th><th>وضعیت</th><th>تاریخ</th></tr>
    {follow_rows if follow_rows else '<tr><td colspan="5">پیگیری بازی ثبت نشده است.</td></tr>'}</table>
    """
    return page("گزارش روزانه", body)

@app.get("/admin/student/{student_id}/reports", response_class=HTMLResponse)
def student_reports(req: Request, student_id: int):
    if (g := guard(req)):
        return g
    c=db.conn()
    s=c.execute("SELECT * FROM students WHERE id=?", (student_id,)).fetchone()
    rows=c.execute("""SELECT dr.*,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='mood') AS mood,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='stress') AS stress,
        (SELECT answer FROM daily_report_answers a WHERE a.report_id=dr.id AND a.question_key='motivation') AS motivation
        FROM daily_reports dr WHERE dr.student_id=? ORDER BY dr.report_date DESC LIMIT 60""",(student_id,)).fetchall()
    mobile_rows = c.execute(
        """SELECT r.subject, r.duration_minutes, r.test_count, r.client_created_at,
                  EXISTS(SELECT 1 FROM mobile_report_feedback f
                         WHERE f.activity_id=r.id) AS has_feedback
           FROM mobile_study_activities r
           WHERE r.student_id=?
           ORDER BY r.client_created_at DESC, r.id DESC LIMIT 45""",
        (student_id,),
    ).fetchall()
    c.close()
    if not s:
        return page("پرونده", "<div class='err'>دانش‌آموز پیدا نشد.</div>")
    trs="".join(
        f"<tr><td>{r['report_date']}</td><td>{r['study_hours'] or 0:g}</td><td>{r['plan_execution'] or 0:g}%</td>"
        f"<td>{r['practice_count'] or 0}</td><td>{esc(r['main_problem'])}</td>"
        f"<td>{esc(r['mood'] or '—')}</td><td>{esc(r['stress'] or '—')}/۵</td>"
        f"<td>{esc(r['motivation'] or '—')}/۵</td><td>{esc(r['status'])}</td>"
        f"<td>{esc(r['analysis_status'])}</td></tr>" for r in rows
    )
    assignment_csrf = req.session.get("assignment_csrf")
    if assignment_csrf is None:
        assignment_csrf = secrets.token_urlsafe(24)
        req.session["assignment_csrf"] = assignment_csrf
    account_csrf = req.session.setdefault("student_account_csrf", secrets.token_urlsafe(24))
    with closing(db.conn()) as account_conn:
        mobile = db.mobile_summary(account_conn, student_id)
        credential_history = account_conn.execute(
            """SELECT event,created_at FROM student_credential_events
               WHERE student_id=? ORDER BY id DESC LIMIT 10""", (student_id,),
        ).fetchall()
    history_labels = {"issue": "صدور کد", "reset": "بازنشانی رمز", "password_changed": "تغییر رمز"}
    credential_items = "".join(
        f"<li>{esc(history_labels.get(event['event'], event['event']))} · {esc(event['created_at'])}</li>"
        for event in credential_history
    )
    service_access = db.has_active_access(student_id)
    access_status = (
        f"{esc(service_access['plan_code'])} · {esc(service_access['expires_at'] or 'بدون انقضا')}"
        if service_access else "اعتبار فعال ثبت نشده است."
    )
    counselors_rows="".join(f"<option value='{r['id']}'>{esc(r['name'])}</option>" for r in db.list_counselors(True))
    active=db.active_counselor(student_id)
    plan = db.mobile_counselor_plan(student_id)["plan"]
    plan_status = "برنامه‌ای منتشر نشده است."
    if plan:
        receipt = (
            f"دریافت تأیید شد ({esc(plan['received_at'])})"
            if plan["received_at"] else "منتظر تأیید دریافت دانش‌آموز"
        )
        plan_status = f"{esc(plan['title'])} — {receipt}"
    mobile_table = "".join(
        f"<tr><td>{esc(r['client_created_at'])}</td><td>{esc(r['subject'])}</td>"
        f"<td>{r['duration_minutes']}</td><td>{r['test_count']}</td>"
        f"<td>{'ثبت شده' if r['has_feedback'] else 'ثبت نشده'}</td></tr>"
        for r in mobile_rows
    )
    family_form = ""
    if db.CENTER_ID:
        from .family_portal import grant_form
        family_form = grant_form(student_id, account_csrf)
    summary=db.weekly_summary(student_id,7)
    notes=db.list_counselor_notes(student_id,10)
    note_rows="".join(f"<li>{esc(n['note'])} <span class='muted'>({esc(n['created_at'])})</span></li>" for n in notes)
    body=f"""
    <h1>📋 گزارش‌های {esc(s['first_name'])} {esc(s['last_name'])}</h1>
    <p>پایه: {esc(s['grade'])} | رشته: {esc(s['track'])}</p>
    <div class="grid">
      <div class="card">مشاور فعلی<div class="n" style="font-size:20px">{esc(active['name']) if active else 'تخصیص نشده'}</div></div>
      <div class="card">مطالعهٔ امروز در اپ<div class="n">{mobile['today_minutes'] if mobile else 0} دقیقه</div></div>
      <div class="card">از شنبه تا امروز در اپ<div class="n">{mobile['calendar_minutes'] if mobile else 0} دقیقه</div></div>
      <div class="card">تست از شنبه در اپ<div class="n">{mobile['calendar_tests'] if mobile else 0}</div></div>
    </div>
    <details><summary>گزارش‌های روزانهٔ بات در هفت روز اخیر (جدا از اپ)</summary>
    <div class="grid">
      <div class="card">روزهای گزارش‌شده<div class="n">{summary['days']}</div></div>
      <div class="card">ساعت مطالعه هفته<div class="n">{summary['study_hours']:.1f}</div></div>
      <div class="card">میانگین اجرای برنامه<div class="n">{summary['execution']:.0f}%</div></div>
      <div class="card">تست/تمرین هفته<div class="n">{summary['practice']}</div></div>
    </div></details>
    <form method="post" action="/admin/student/{student_id}/assign-counselor" class="card">
      <input type="hidden" name="csrf" value="{esc(assignment_csrf)}">
      <label>تخصیص مشاور</label>
      <select name="counselor_id" required>{counselors_rows or '<option value="">ابتدا مشاور اضافه کنید</option>'}</select>
      <button>ثبت تخصیص</button>
    </form>
    <form method="post" action="/admin/student/{student_id}/note" class="card">
      <label>یادداشت مشاور/مدیر</label><textarea name="note" required></textarea>
      <button>ثبت یادداشت</button>
    </form>
    {family_form}
    <form method="post" action="/admin/student/{student_id}/curriculum" class="card">
      <input type="hidden" name="csrf" value="{esc(account_csrf)}">
      <input type="hidden" name="revision" value="{_profile_revision(student_id,s)}">
      <h2>پایه و رشتهٔ دانش‌آموز</h2>
      <label>پایه<input name="grade" maxlength="25" required value="{esc(s['grade'])}"></label>
      <label>رشته<input name="track" maxlength="50" value="{esc(s['track'] or '')}"></label>
      <button>ذخیرهٔ پایه و رشته</button>
    </form>
    <form method="post" action="/admin/student/{student_id}/credentials" class="card">
      <input type="hidden" name="csrf" value="{esc(account_csrf)}">
      <h2>ورود مستقل دانش‌آموز</h2>
      <p>صدور رمز موقت برای بازیابی، نشست‌های قبلی ورود با کد را باطل می‌کند.</p>
      <button>صدور کد یا بازنشانی رمز</button>
      <ul>{credential_items}</ul>
    </form>
    <form method="post" action="/admin/student/{student_id}/service-access" class="card">
      <input type="hidden" name="csrf" value="{esc(account_csrf)}">
      <h2>اعتبار خدمات دانش‌آموز</h2><p>{access_status}</p>
      <label>طرح<select name="plan_code"><option>Core</option><option>Pro</option><option>Elite</option></select></label>
      <label>روز اعتبار<input type="number" name="days" min="1" max="365" value="30" required></label>
      <button>ثبت یا تمدید اعتبار</button>
    </form>
    <section aria-label="گزارش‌های Apex360">
      <h2>گزارش‌های Apex360</h2>
      <p>برنامه مشاور: {plan_status}</p>
      <table><tr><th>زمان ثبت (UTC)</th><th>درس</th><th>دقیقه مطالعه</th><th>تست</th><th>بازخورد</th></tr>
      {mobile_table or '<tr><td colspan="5">گزارش Apex360 ثبت نشده است.</td></tr>'}</table>
    </section>
    <h3>یادداشت‌های اخیر</h3><ul>{note_rows or '<li>یادداشتی ثبت نشده است.</li>'}</ul>
    <table><tr><th>تاریخ</th><th>مطالعه</th><th>اجرای برنامه</th><th>تست/تمرین</th><th>مشکل اصلی</th><th>حال روحی</th><th>استرس</th><th>انگیزه</th><th>وضعیت</th><th>تحلیل</th></tr>
    {trs if trs else '<tr><td colspan="10">گزارشی ثبت نشده است.</td></tr>'}</table>
    """
    return page("گزارش‌های دانش‌آموز", body)


@app.post("/admin/followup/{followup_id}/complete")
def complete_followup(req: Request, followup_id: int):
    if (g := guard(req)): return g
    db.complete_followup(followup_id)
    return RedirectResponse("/admin/daily-reports", status_code=303)

@app.post("/admin/student/{student_id}/note")
def add_note(req: Request, student_id: int, note: str = Form(...)):
    if (g := guard(req)): return g
    db.add_counselor_note(student_id, None, note.strip())
    return RedirectResponse(f"/admin/student/{student_id}/reports", status_code=303)

@app.get("/admin/counselors", response_class=HTMLResponse)
def counselors(req: Request):
    if (g := guard(req)): return g
    rows=db.list_counselors(False)
    c=db.conn()
    accounts={r["counselor_id"]:r for r in c.execute("SELECT counselor_id,username,active FROM counselor_accounts").fetchall()}
    c.close()
    trs="".join(
        f"<tr><td>{r['id']}</td><td>{esc(r['name'])}</td><td>{esc(r['telegram_id'])}</td>"
        f"<td>{'فعال' if r['active'] else 'غیرفعال'}</td><td>{esc(accounts[r['id']]['username'] if r['id'] in accounts else 'تنظیم نشده')}</td>"
        f"<td><form method='post' action='/admin/counselors/account'>"
        f"<input type='hidden' name='counselor_id' value='{r['id']}'>"
        f"<input name='username' placeholder='نام کاربری جدید' required>"
        f"<input type='password' name='password' placeholder='رمز حداقل ۱۲ کاراکتر' minlength='12' required>"
        f"<button>ایجاد/بازنشانی دسترسی</button></form></td></tr>" for r in rows)
    body=f"""
    <h1>👨‍🏫 مشاوران</h1>
    <p class="muted">برای ورود اختصاصی هر مشاور، نام کاربری و رمز قوی (حداقل ۱۲ کاراکتر) تنظیم کنید. رمز ذخیره‌شده به صورت هش است و قابل مشاهده نیست.</p>
    <p class="ok">پنل مشاور: <a href="/counselor/login">/counselor/login</a></p>
    <form method="post" action="/admin/counselors/add" class="card">
      <label>نام مشاور</label><input name="name" required>
      <label>Telegram ID (اختیاری، برای اعلان)</label><input name="telegram_id" inputmode="numeric">
      <button>افزودن مشاور</button>
    </form>
    <table><tr><th>ID</th><th>نام</th><th>Telegram ID</th><th>وضعیت</th><th>نام کاربری پنل</th><th>ایجاد/بازنشانی ورود</th></tr>
    {trs if trs else '<tr><td colspan="6">هنوز مشاوری ثبت نشده است.</td></tr>'}</table>
    """
    return page("مشاوران",body)

@app.post("/admin/counselors/add")
def add_counselor(req: Request, name: str = Form(...), telegram_id: str = Form("")):
    if (g := guard(req)): return g
    tid=int(telegram_id) if telegram_id.strip().isdigit() else None
    db.add_counselor(name.strip(),tid)
    return RedirectResponse("/admin/counselors", status_code=303)

@app.post("/admin/counselors/account")
def set_counselor_account(req: Request, counselor_id: int = Form(...), username: str = Form(...), password: str = Form(...)):
    if (g := guard(req)): return g
    username=username.strip()
    if len(username)<4 or len(password)<12:
        return page("داده نامعتبر", "<div class='err'>نام کاربری حداقل ۴ و رمز عبور حداقل ۱۲ کاراکتر باشد.</div><a class='btn' href='/admin/counselors'>بازگشت</a>")
    c=db.conn()
    exists=c.execute("SELECT id FROM counselors WHERE id=? AND active=1",(counselor_id,)).fetchone()
    if not exists:
        c.close()
        return page("مشاور یافت نشد", "<div class='err'>مشاور فعال پیدا نشد.</div>")
    try:
        c.execute("""INSERT INTO counselor_accounts(counselor_id,username,password_hash,active)
                     VALUES(?,?,?,1)
                     ON CONFLICT(counselor_id) DO UPDATE SET username=excluded.username,
                     password_hash=excluded.password_hash,active=1,updated_at=CURRENT_TIMESTAMP""",
                  (counselor_id,username,_hash_password(password)))
        c.commit()
    except sqlite3.IntegrityError:
        c.close()
        return page("نام کاربری تکراری", "<div class='err'>این نام کاربری قبلاً استفاده شده است؛ نام دیگری انتخاب کنید.</div><a class='btn' href='/admin/counselors'>بازگشت</a>")
    c.close()
    return RedirectResponse("/admin/counselors",status_code=303)

@app.post("/admin/student/{student_id}/assign-counselor")
def assign_counselor_admin(req: Request, student_id: int, counselor_id: int = Form(...),
                           csrf: str = Form("", max_length=128)):
    if (g := guard(req)): return g
    expected = req.session.get("assignment_csrf")
    if not expected or not secrets.compare_digest(expected.encode(), csrf.encode()):
        raise HTTPException(403, "invalid_assignment_form_token")
    if not db.assign_counselor(student_id, counselor_id):
        raise HTTPException(404, "student_or_active_counselor_unavailable")
    return RedirectResponse(f"/admin/student/{student_id}/reports", status_code=303)


# ---------- Direct student access search ----------

@app.get("/admin/access-search", response_class=HTMLResponse)
def access_search(req: Request, q: str = ""):
    if (g := guard(req)):
        return g

    q = (q or "").strip()
    rows = []
    if q:
        c = db.conn()
        like = f"%{q}%"
        rows = c.execute(
            """SELECT id, first_name, last_name, username, telegram_id, grade, track
                      FROM students
                     WHERE CAST(telegram_id AS TEXT) LIKE ?
                        OR COALESCE(username,'') LIKE ?
                        OR COALESCE(first_name,'') LIKE ?
                        OR COALESCE(last_name,'') LIKE ?
                        OR (COALESCE(first_name,'') || ' ' || COALESCE(last_name,'')) LIKE ?
                     ORDER BY id DESC LIMIT 100""",
            (like, like, like, like, like),
        ).fetchall()
        c.close()

    trs = []
    for r in rows:
        access = db.get_student_access(r["id"])
        if access and access["status"] == "active":
            access_text = f"فعال تا {esc(access['expires_at'])}"
        elif access:
            access_text = f"غیرفعال ({esc(access['status'])})"
        else:
            access_text = "بدون دسترسی"
        trs.append(
            f"""<tr>
              <td>{r['id']}</td>
              <td><a href="/admin/student/{r['id']}">{esc(r['first_name'])} {esc(r['last_name'])}</a></td>
              <td>{esc(r['username'])}</td><td>{esc(r['telegram_id'])}</td>
              <td>{esc(r['grade'])} {esc(r['track'])}</td><td>{access_text}</td>
              <td><form method="post" action="/admin/access-search/grant" style="margin:0">
                    <input type="hidden" name="student_id" value="{r['id']}">
                    <input type="hidden" name="q" value="{esc(q)}">
                    <input name="days" type="number" min="1" max="365" value="30" style="width:80px">
                    <button>فعال‌سازی</button>
                  </form></td>
            </tr>"""
        )

    body = f"""
    <h1>🔎 جستجوی مستقیم دانش‌آموز</h1>
    <p class="muted">این بخش فقط پرونده موجود را پیدا می‌کند؛ رکورد جدید نمی‌سازد و اطلاعات قبلی را حذف یا بازنویسی نمی‌کند.</p>
    <form method="get" class="card">
      <label>نام، نام خانوادگی، نام کاربری تلگرام یا Telegram ID</label>
      <input name="q" value="{esc(q)}" placeholder="مثلاً MohsenTsani یا محسن تصدیقی" autofocus>
      <button>جستجو</button>
    </form>
    <table>
      <tr><th>ID</th><th>نام</th><th>Username</th><th>Telegram ID</th><th>پایه/رشته</th><th>دسترسی</th><th>عملیات</th></tr>
      {''.join(trs) if trs else '<tr><td colspan="7">برای شروع، عبارت جستجو را وارد کنید.</td></tr>'}
    </table>
    <div class="actions"><a class="btn" href="/admin/access">بازگشت به دسترسی و تمدید</a></div>
    """
    return page("جستجوی مستقیم دانش‌آموز", body)


@app.post("/admin/access-search/grant")
def access_search_grant(req: Request, student_id: int = Form(...), days: int = Form(30), q: str = Form("")):
    if (g := guard(req)):
        return g
    student = db.get_student(student_id)
    if not student:
        return page("خطا", "<div class='err'>دانش‌آموز یافت نشد.</div>")
    days = max(1, min(int(days), 365))
    db.grant_access(
        student_id,
        days,
        plan_code=f"access_{days}",
        actor="admin",
        note=f"فعال‌سازی مستقیم {days} روزه از جستجوی دانش‌آموز",
    )
    return RedirectResponse(f"/admin/access-search?q={q}", status_code=303)


# ---------- CRM / Call-center / Sales ----------

@app.get("/admin/crm", response_class=HTMLResponse)
def crm_dashboard(req: Request):
    if (g := guard(req)):
        return g
    m=db.crm_stats()
    body=f"""
    <h1>📇 CRM و پیگیری فروش</h1>
    <div class="grid">
      <div class="card">کل سرنخ‌ها<div class="n">{m['total_leads']}</div></div>
      <div class="card">در انتظار تماس<div class="n">{m['lead']}</div></div>
      <div class="card">تماس گرفته‌شده<div class="n">{m['contacted']}</div></div>
      <div class="card">علاقه‌مند<div class="n">{m['interested']}</div></div>
      <div class="card">پیگیری<div class="n">{m['followup']}</div></div>
      <div class="card">ثبت‌نام‌شده<div class="n">{m['registered']}</div></div>
      <div class="card">از دست‌رفته<div class="n">{m['lost']}</div></div>
      <div class="card">پیگیری باز<div class="n">{m['open_followups']}</div></div>
      <div class="card">درآمد ثبت‌شده<div class="n">{m['revenue']:,.0f}</div></div>
    </div>
    <div class="actions">
      <a class="btn primary" href="/admin/leads">📞 صف تماس</a>
      <a class="btn" href="/admin/registrations">💰 ثبت خدمات</a>
      <a class="btn" href="/admin/kpi">📈 KPI مشاوران</a>
    </div>
    <p class="muted">تغییر وضعیت و ثبت تماس فقط به رکورد CRM اضافه می‌کند و اطلاعات پرونده دانش‌آموز را پاک یا بازنویسی نمی‌کند.</p>
    """
    return page("CRM",body)

@app.get("/admin/leads", response_class=HTMLResponse)
def leads(req: Request, status: str = ""):
    if (g := guard(req)):
        return g
    rows=db.list_leads(status.strip() or None)
    trs=""
    for r in rows:
        trs += f"""<tr>
        <td><a href="/admin/lead/{r['id']}">{r['id']}</a></td>
        <td>{esc(r['name'])}</td><td>{esc(r['phone'])}</td><td>{esc(r['source'])}</td>
        <td>{esc(r['status'])}</td><td>{r['contacts']}</td><td>{esc(r['updated_at'])}</td></tr>"""
    body=f"""<h1>📞 صف تماس و سرنخ‌ها</h1>
    <div class="actions">
      <a class="btn" href="/admin/leads?status=lead">فقط جدیدها</a>
      <a class="btn" href="/admin/leads?status=contacted">تماس‌شده</a>
      <a class="btn" href="/admin/leads?status=interested">علاقه‌مند</a>
      <a class="btn" href="/admin/leads?status=followup">پیگیری</a>
      <a class="btn" href="/admin/leads">همه</a>
    </div>
    <table><tr><th>ID</th><th>نام</th><th>تلفن</th><th>منبع</th><th>وضعیت</th><th>تعداد تماس</th><th>آخرین تغییر</th></tr>
    {trs or '<tr><td colspan="7">سرنخی ثبت نشده است.</td></tr>'}</table>"""
    return page("سرنخ‌ها",body)

@app.get("/admin/lead/{lid}", response_class=HTMLResponse)
def lead(req: Request,lid:int):
    if (g := guard(req)):
        return g
    d=db.lead_details(lid)
    l=d["lead"]
    if not l:
        return page("یافت نشد","<div class='err'>سرنخ یافت نشد.</div>")
    contacts="".join(f"<tr><td>{esc(x['contacted_at'])}</td><td>{esc(x['result'])}</td><td>{esc(x['note'])}</td></tr>" for x in d["contacts"])
    history="".join(f"<tr><td>{esc(x['created_at'])}</td><td>{esc(x['old_status'])}</td><td>{esc(x['new_status'])}</td></tr>" for x in d["history"])
    body=f"""
    <h1>📞 سرنخ #{l['id']}</h1>
    <p><b>{esc(l['name'])}</b> | تلفن: {esc(l['phone'])} | منبع: {esc(l['source'])}</p>
    <p>وضعیت فعلی: <b>{esc(l['status'])}</b></p>
    <h2>ثبت تماس</h2>
    <form method="post" action="/admin/lead/{lid}/contact">
      <select name="result" required>
        <option value="contacted">تماس برقرار شد</option>
        <option value="interested">علاقه‌مند شد</option>
        <option value="followup">نیاز به پیگیری</option>
        <option value="registered">ثبت‌نام کرد</option>
        <option value="lost">عدم پیگیری/از دست‌رفته</option>
      </select>
      <textarea name="note" placeholder="خلاصه تماس، نیاز، زمان پیگیری و نکات مهم"></textarea>
      <button type="submit">ثبت تماس و تغییر وضعیت</button>
    </form>
    <h2>تاریخچه تماس</h2>
    <table><tr><th>زمان</th><th>نتیجه</th><th>یادداشت</th></tr>{contacts or '<tr><td colspan="3">هنوز تماسی ثبت نشده است.</td></tr>'}</table>
    <h2>تاریخچه وضعیت</h2>
    <table><tr><th>زمان</th><th>قبلی</th><th>جدید</th></tr>{history or '<tr><td colspan="3">تغییری ثبت نشده است.</td></tr>'}</table>
    """
    return page("جزئیات سرنخ",body)

@app.post("/admin/lead/{lid}/contact")
async def lead_contact(req: Request,lid:int):
    if (g := guard(req)):
        return g
    form=dict(await req.form())
    result=str(form.get("result","contacted"))
    note=str(form.get("note","")).strip()
    if result not in {"contacted","interested","followup","registered","lost"}:
        result="contacted"
    db.add_lead_contact(lid,result,note)
    if result=="followup":
        d=db.lead_details(lid); l=d["lead"]
        if l:
            c=db.conn()
            s=c.execute("SELECT id FROM students WHERE telegram_id=?",(l["telegram_id"],)).fetchone() if l["telegram_id"] else None
            c.close()
            if s: db.create_followup(s["id"],"call_followup","normal",None,note)
    return RedirectResponse(f"/admin/lead/{lid}",status_code=303)

@app.get("/admin/registrations", response_class=HTMLResponse)
def registrations(req: Request):
    if (g := guard(req)):
        return g
    c=db.conn()
    rows=c.execute("""SELECT r.*,s.first_name,s.last_name FROM registrations r
                     JOIN students s ON s.id=r.student_id ORDER BY r.id DESC LIMIT 300""").fetchall()
    c.close()
    sales=db.sales_summary(30)
    trs="".join(f"<tr><td>{r['id']}</td><td><a href='/admin/student/{r['student_id']}'>{esc(r['first_name'])} {esc(r['last_name'])}</a></td><td>{esc(r['service'])}</td><td>{r['amount']:,.0f}</td><td>{esc(r['status'])}</td><td>{esc(r['created_at'])}</td></tr>" for r in rows)
    sr="".join(f"<tr><td>{esc(r['service'])}</td><td>{r['count']}</td><td>{r['revenue']:,.0f}</td></tr>" for r in sales)
    body=f"""
    <h1>💰 ثبت‌نام خدمات و فروش</h1>
    <div class="actions"><a class="btn primary" href="/admin/registration/new">➕ ثبت فروش/خدمت</a></div>
    <h2>فروش ۳۰ روز اخیر</h2>
    <table><tr><th>خدمت</th><th>تعداد</th><th>درآمد</th></tr>{sr or '<tr><td colspan="3">داده‌ای نیست.</td></tr>'}</table>
    <h2>ثبت‌نام‌ها</h2>
    <table><tr><th>ID</th><th>دانش‌آموز</th><th>خدمت</th><th>مبلغ</th><th>وضعیت</th><th>زمان</th></tr>{trs or '<tr><td colspan="6">ثبت‌نامی نیست.</td></tr>'}</table>
    """
    return page("فروش",body)

@app.get("/admin/registration/new", response_class=HTMLResponse)
def registration_new(req: Request):
    if (g := guard(req)):
        return g
    students=db.list_students(1000)
    opts="".join(f"<option value='{s['id']}'>{esc(s['first_name'])} {esc(s['last_name'])} — {esc(s['phone'])}</option>" for s in students)
    body=f"""<h1>➕ ثبت خدمت/فروش</h1>
    <form method="post">
      <select name="student_id" required>{opts}</select>
      <input name="service" placeholder="نام خدمت؛ مثال: کوچینگ سالانه" required>
      <input name="amount" type="number" step="1" min="0" placeholder="مبلغ تومان" required>
      <select name="status"><option value="registered">ثبت‌نام</option><option value="paid">پرداخت‌شده</option><option value="pending">در انتظار پرداخت</option></select>
      <button type="submit">ثبت</button>
    </form>"""
    return page("ثبت فروش",body)

@app.post("/admin/registration/new")
async def registration_new_post(req: Request):
    if (g := guard(req)):
        return g
    form=dict(await req.form())
    try:
        db.register_service(int(form["student_id"]),str(form["service"]).strip(),float(form["amount"]),str(form.get("status","registered")))
        return RedirectResponse("/admin/registrations",status_code=303)
    except Exception as e:
        return page("خطا",f"<div class='err'>{esc(e)}</div>")

@app.get("/admin/kpi", response_class=HTMLResponse)
def kpi(req: Request):
    if (g := guard(req)):
        return g
    m=db.crm_stats()
    rows=db.counselor_kpi(30)
    trs="".join(f"<tr><td>{esc(r['name'])}</td><td>{r['assigned']}</td><td>{r['notes']}</td><td>{r['followups_created']}</td><td>{r['followups_done']}</td></tr>" for r in rows)
    body=f"""
    <h1>📈 KPI تیم</h1>
    <p class="muted">بازه عملکرد مشاوران: ۳۰ روز اخیر. اعداد توصیفی‌اند و برای پایش عملیات استفاده می‌شوند.</p>
    <div class="grid">
      <div class="card">کل سرنخ<div class="n">{m['total_leads']}</div></div>
      <div class="card">کل تماس‌ها<div class="n">{m['contacts']}</div></div>
      <div class="card">پیگیری باز<div class="n">{m['open_followups']}</div></div>
      <div class="card">درآمد ثبت‌شده<div class="n">{m['revenue']:,.0f}</div></div>
    </div>
    <table><tr><th>مشاور</th><th>دانش‌آموز فعال</th><th>یادداشت ۳۰روزه</th><th>پیگیری ایجادشده</th><th>پیگیری تکمیل‌شده</th></tr>
    {trs or '<tr><td colspan="5">مشاوری ثبت نشده است.</td></tr>'}</table>
    """
    return page("KPI تیم",body)


@app.get("/admin/call-center", response_class=HTMLResponse)
def call_center_dashboard(req: Request):
    if (g := guard(req)):
        return g
    s=db.call_center_summary(30)
    rows=db.call_center_kpi(30)
    agents=db.list_call_center_agents(False)
    trs="".join(f"<tr><td>{esc(r['name'])}</td><td>{r['calls']}</td><td>{r['effective_calls']}</td><td>{r['conversions']}</td><td>{r['revenue']:,.0f}</td></tr>" for r in rows)
    opts="".join(f"<option value='{a['id']}'>{esc(a['name'])}</option>" for a in agents if a['active'])
    body=f"""
    <h1>📞 کال‌سنتر</h1>
    <div class="grid">
      <div class="card">کل تماس<div class="n">{s['calls']}</div></div>
      <div class="card">تماس مؤثر<div class="n">{s['effective_calls']}</div></div>
      <div class="card">تبدیل<div class="n">{s['conversions']}</div></div>
      <div class="card">درآمد ثبت‌شده<div class="n">{s['revenue']:,.0f}</div></div>
    </div>
    <div class="actions"><a class="btn" href="/admin/leads">📋 صف سرنخ</a><a class="btn" href="/admin/call-center/agents">👥 اعضای تیم</a></div>
    <table><tr><th>کارشناس</th><th>تماس</th><th>مؤثر</th><th>تبدیل</th><th>درآمد مرتبط</th></tr>{trs or '<tr><td colspan="5">داده‌ای ثبت نشده است.</td></tr>'}</table>
    """
    return page("کال‌سنتر",body)

@app.get("/admin/call-center/agents", response_class=HTMLResponse)
def call_center_agents(req: Request):
    if (g := guard(req)):
        return g
    rows=db.list_call_center_agents(False)
    trs="".join(f"<tr><td>{r['id']}</td><td>{esc(r['name'])}</td><td>{esc(r['phone'])}</td><td>{r['monthly_base']:,.0f}</td><td>{r['commission_rate']*100:.1f}%</td><td>{'فعال' if r['active'] else 'غیرفعال'}</td></tr>" for r in rows)
    body=f"""
    <h1>👥 اعضای کال‌سنتر</h1>
    <form method="post" action="/admin/call-center/agents/add" class="card">
      <input name="name" placeholder="نام کارشناس" required>
      <input name="phone" placeholder="تلفن">
      <input name="monthly_base" type="number" value="2500000" min="0">
      <input name="commission_rate" type="number" value="5" step="0.1" min="0" max="100">
      <button>افزودن</button>
    </form>
    <p class="muted">پیش‌فرض: ۲۵۰۰۰۰۰۰ ریال/تومان؟ مبلغ در این سیستم بر اساس تومان ثبت می‌شود. نرخ پیش‌فرض کمیسیون ۵٪ است.</p>
    <table><tr><th>ID</th><th>نام</th><th>تلفن</th><th>پایه ماهانه</th><th>کمیسیون</th><th>وضعیت</th></tr>{trs or '<tr><td colspan="6">اعضایی ثبت نشده‌اند.</td></tr>'}</table>
    """
    return page("اعضای کال‌سنتر",body)

@app.post("/admin/call-center/agents/add")
def call_center_agent_add(req: Request, name: str = Form(...), phone: str = Form(""), monthly_base: float = Form(2500000), commission_rate: float = Form(5)):
    if (g := guard(req)): return g
    db.add_call_center_agent(name,phone,monthly_base,commission_rate/100)
    return RedirectResponse("/admin/call-center/agents",status_code=303)


@app.get("/admin/access", response_class=HTMLResponse)
def access_page(req: Request):
    if (g := guard(req)):
        return g
    db.expire_access()
    pending=db.list_access_requests("pending",300)
    active=db.list_access_requests("active",300)
    rows=""
    for r in pending:
        rows += f"""<tr>
          <td>{r['student_id']}</td><td>{esc(r['first_name'])} {esc(r['last_name'])}</td>
          <td>{esc(r['grade'])}</td><td>{esc(r['track'])}</td>
          <td>{esc(r['phone'])}</td><td>{esc({'access_30':'۳۰ روزه','access_60':'۶۰ روزه','access_90':'۹۰ روزه'}.get(r['plan_code'],r['plan_code']))}</td>
          <td><form method="post" action="/admin/access/grant">
             <input type="hidden" name="student_id" value="{r['student_id']}">
             <input type="hidden" name="plan_code" value="{esc(r['plan_code'])}">
             <input name="days" value="{30 if r['plan_code']!='access_60' and r['plan_code']!='access_90' else (60 if r['plan_code']=='access_60' else 90)}" style="width:70px">
             <button>تأیید و فعال‌سازی</button>
          </form></td>
        </tr>"""
    body=f"""
    <h1>🔐 دسترسی و تمدید دانش‌آموزان</h1>
    <p class="muted">درخواست‌های ۳۰/۶۰/۹۰ روزه از ربات ثبت می‌شوند. تأیید از این پنل انجام می‌شود؛ هیچ رکورد دانش‌آموز یا سابقه‌ای در این فرایند حذف نمی‌شود.</p>
    <table><tr><th>ID</th><th>دانش‌آموز</th><th>پایه</th><th>رشته</th><th>تماس</th><th>پلن درخواستی</th><th>عملیات</th></tr>
    {rows or '<tr><td colspan="7">درخواست معلقی وجود ندارد.</td></tr>'}</table>
    <h2>دسترسی‌های فعال</h2>
    <table><tr><th>ID</th><th>دانش‌آموز</th><th>پایه</th><th>رشته</th><th>نوع</th><th>شروع</th><th>انقضا</th></tr>
    {"".join(f"<tr><td>{r['student_id']}</td><td>{esc(r['first_name'])} {esc(r['last_name'])}</td><td>{esc(r['grade'])}</td><td>{esc(r['track'])}</td><td>{esc(r['plan_code'])}</td><td>{esc(r['starts_at'])}</td><td>{esc(r['expires_at'])}</td></tr>" for r in active) or '<tr><td colspan="7">دسترسی فعالی وجود ندارد.</td></tr>'}</table>
    <div class="actions"><a class="btn" href="/admin/students">مشاهده دانش‌آموزان</a></div>
    """
    return page("دسترسی و تمدید",body)

@app.post("/admin/access/grant")
def access_grant(req: Request, student_id: int = Form(...), days: int = Form(30), plan_code: str = Form("approved")):
    if (g := guard(req)):
        return g
    days=max(1,min(int(days),365))
    plan_code=(plan_code or "approved").strip()[:50]
    db.grant_access(student_id,days,plan_code=plan_code,actor="admin",note=f"فعال‌سازی {days} روزه از پنل")
    return RedirectResponse("/admin/access",status_code=303)
