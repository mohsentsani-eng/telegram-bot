"""Check the public Apex360 contract on an approved HTTPS test origin."""
import argparse
import re
import ssl
from urllib.parse import urlsplit

import httpx


def check_origin(origin: str, *, bot: str = "TaranomHamDeliBot",
                 ca_file: str | None = None, require_advisor: bool = False,
                 student_code: bool = False, center: bool = False) -> None:
    if center:
        require_advisor = student_code = True
    if not student_code and not re.fullmatch(r"[a-zA-Z0-9_]{2,29}[bB][oO][tT]", bot):
        raise ValueError("Expected a Telegram bot username without @")
    parsed = urlsplit(origin)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username is not None
            or parsed.path not in ("", "/") or "?" in origin or "#" in origin):
        raise ValueError("Supply an approved HTTPS origin without credentials, path, query or fragment")
    tls = ssl.create_default_context(cafile=ca_file)
    with httpx.Client(base_url=origin, verify=tls, trust_env=False,
                      follow_redirects=False, timeout=8) as client:
        check_contract(client, bot, require_advisor, student_code, center)


def check_contract(client, bot, require_advisor, student_code, center):
    paths = ["/api/v1/mobile/health", "/api/v1/mobile/capabilities", "/admin/login", "/counselor/login"]
    if center:
        paths.append("/family/login")
    for path in paths:
        response = client.get(path)
        if response.status_code != 200:
            if response.status_code == 404 and response.headers.get("x-railway-fallback") == "true":
                raise ValueError(f"{path}: the configured Railway origin has no active application (HTTP 404)")
            raise ValueError(f"{path}: expected HTTP 200, got {response.status_code}")
        if response.headers.get("cache-control") != "no-store":
            raise ValueError(f"{path}: missing private-response cache policy")
        if center and (response.headers.get("referrer-policy") != "same-origin"
                       or response.headers.get("x-frame-options") != "DENY"
                       or "max-age=" not in response.headers.get("strict-transport-security", "")):
            raise ValueError(f"{path}: missing center browser safeguards")
        if path.endswith("/health"):
            data = response.json()
            if data.get("service") != "taranom-mobile-api" or data.get("ok") is not True:
                raise ValueError(f"{path}: unexpected API identity")
        elif path.endswith("/capabilities"):
            data = response.json()
            workflow_version = data.get("student_workflow_version")
            if (data.get("api_version") != 1
                    or type(workflow_version) is not int
                    or workflow_version < 17
                    or not all(data.get(key) is True for key in
                               ("counselor_assignment", "plan_receipts", "report_feedback"))):
                raise ValueError(f"{path}: incompatible student workflow")
            if center and data.get("authentication") != "student-code":
                raise ValueError(f"{path}: not an independent center")
            if require_advisor:
                missing = [key for key in ("advisor_messages", "advisor_aac", "plan_tasks")
                           if data.get(key) is not True]
                if missing:
                    raise ValueError(f"{path}: missing required advisor capabilities: {', '.join(missing)}")
            if student_code:
                if data.get("student_code_auth") is not True or data.get("personal_plan_sync") is not True:
                    raise ValueError(f"{path}: missing student-code login or personal plan sync")
            elif (data.get("authentication") != "telegram-deep-link-approval"
                  or data.get("telegram_bot_username", "TaranomHamDeliBot") != bot):
                raise ValueError(f"{path}: Telegram bot differs from the expected build configuration")
        elif "text/html" not in response.headers.get("content-type", ""):
            raise ValueError(f"{path}: expected an HTML login page")
    if center:
        for path, target in (("/family", "/family/login"), ("/admin", "/admin/login"),
                             ("/counselor", "/counselor/login")):
            response = client.get(path)
            if response.status_code != 303 or response.headers.get("location") != target:
                raise ValueError(f"{path}: anonymous session not redirected to login")
        if client.get("/api/v1/mobile/student/counselor").status_code != 401:
            raise ValueError("Anonymous API access was not refused")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin")
    parser.add_argument("--bot", default="TaranomHamDeliBot")
    parser.add_argument("--ca-file", help="Trust root for an isolated HTTPS rehearsal")
    parser.add_argument("--require-advisor", action="store_true", help="Require advisor voice, messages and tasks")
    parser.add_argument("--student-code", action="store_true", help="Check independent login instead of Telegram")
    parser.add_argument("--center", action="store_true", help="Require the independent center, three protected portals and student-code workflow")
    args = parser.parse_args()
    try:
        check_origin(args.origin, bot=args.bot, ca_file=args.ca_file, require_advisor=args.require_advisor,
                     student_code=args.student_code, center=args.center)
    except (ValueError, OSError, httpx.HTTPError) as error:
        parser.exit(1, f"Apex360 HTTPS check failed: {error}\n")
    print("Apex360 center contract, anonymous access checks and three login pages verified."
          if args.center else "Apex360 HTTPS contract and both panel login pages verified.")


if __name__ == "__main__":
    main()
