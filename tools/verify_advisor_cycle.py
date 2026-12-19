"""Exercise the browser portals and Flutter student UI on loopback TLS or the approved isolated Railway pilot."""
import os, secrets, shutil, time, subprocess, json, socket, sys
from pathlib import Path
from tempfile import TemporaryDirectory
from contextlib import ExitStack
import multiprocessing
import uvicorn

repo = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(repo))

PILOT_ORIGIN = "https://apex360-staging-staging.up.railway.app"


def pilot_browser(pw, root):
    # A disposable browser profile trusts the workspace CA only for this check.
    options = {}
    if os.getenv("HTTPS_PROXY"):
        options["proxy"] = {"server": os.environ["HTTPS_PROXY"]}
    if os.getenv("CODEX_PROXY_CERT"):
        for directory in (".pki/nssdb", ".local/share/pki/nssdb"):
            path = root / directory
            path.mkdir(parents=True)
            subprocess.run(["certutil", "-N", "--empty-password", "-d", "sql:" + str(path)], check=True)
            subprocess.run(["certutil", "-A", "-d", "sql:" + str(path), "-n", "environment",
                            "-t", "C,,", "-i", os.environ["CODEX_PROXY_CERT"]], check=True)
    return pw.chromium.launch(executable_path=shutil.which("chromium"),
                              env={**os.environ, "HOME": str(root)}, **options)


def run(pilot=False):
    with TemporaryDirectory(prefix='apex360-qa-') as directory, ExitStack() as stack:
        root = Path(directory)
        from playwright.sync_api import sync_playwright
        pw = stack.enter_context(sync_playwright())
        if pilot:
            import httpx
            from tools.apex_staging import pilot_passwords, time_remaining
            ticket = os.environ.pop("APEX_STAGING_RUN")
            cutoff = ticket.partition("|")[0]
            if time_remaining(cutoff) < 120:
                raise RuntimeError("Insufficient time before automatic shutdown")
            manager_password, advisor_password = pilot_passwords(ticket, cutoff)
            ADMIN_USERNAME, COUNSELOR_USERNAME = "apex-pilot", "apex-staging-counselor"
            origin = PILOT_ORIGIN
            caps = httpx.get(origin + "/api/v1/mobile/capabilities").raise_for_status().json()
            assert caps["authentication"] == "student-code" and caps["personal_plan_sync"]
            assert httpx.get(origin + "/api/v1/mobile/student/counselor").status_code == 401
            browser = pilot_browser(pw, root)
        else:
            os.environ.update(DATABASE_PATH=str(root / 'fixture.sqlite3'), ADMIN_PASSWORD=secrets.token_urlsafe(24),
                              ADMIN_SECRET=secrets.token_urlsafe(32))
            from app import admin
            from tools.mobile_test_api import ADMIN_USERNAME, COUNSELOR_USERNAME, seed
            os.environ["ADMIN_USERNAME"] = ADMIN_USERNAME
            from tools.mobile_conference import PORT, certificate
            cert, key = certificate(root)
            shutil.copy(cert, root / 'cert.pem')
            # A certificate from another session must never authorize this server.
            (root / 'other').mkdir()
            certificate(root / 'other')
            advisor_password = secrets.token_urlsafe(24)
            counselor_id = seed(advisor_password,preconfigured=False)
            port = PORT
            origin=f'https://127.0.0.1:{port}'
            from tools.apex_center import center_card
            import uuid
            admin.app.state.student_code_only = True
            admin.app.state.center_id = str(uuid.uuid4())
            card, pairing_code = center_card(origin, admin.app.state.center_id, cert.read_text())
            (root/'apex-center.json').write_bytes(card)
            (root/'pairing.txt').write_text(pairing_code)
            def start():
                server = uvicorn.Server(uvicorn.Config(admin.app, host='127.0.0.1',port=port,ssl_keyfile=str(key),ssl_certfile=str(cert),access_log=False,log_level='error'))
                process = multiprocessing.get_context('fork').Process(target=server.run)
                process.start()
                def stop():
                    if process.is_alive():
                        process.terminate()
                        process.join(2)
                        if process.is_alive():
                            process.kill()
                            process.join(2)
                    assert not process.is_alive()
                stack.callback(stop)
                for _ in range(100):
                    with socket.socket() as probe:
                        if probe.connect_ex(('127.0.0.1',port)) == 0: break
                    time.sleep(.05)
                assert process.is_alive()
                return stop
            stop = start()
            from cryptography import x509
            from cryptography.hazmat.primitives import serialization
            import base64, hashlib
            pub=x509.load_pem_x509_certificate(cert.read_bytes()).public_key().public_bytes(
                serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)
            pin=base64.b64encode(hashlib.sha256(pub).digest()).decode()
            browser=pw.chromium.launch(executable_path=shutil.which('chromium'), args=['--ignore-certificate-errors-spki-list='+pin])
            manager_password = os.environ['ADMIN_PASSWORD']
        stack.callback(browser.close)
        manager=browser.new_context().new_page()
        advisor=browser.new_context().new_page()
        for page,login,user,password in [
            (manager,'/admin/login',ADMIN_USERNAME,manager_password),
            (advisor,'/counselor/login',COUNSELOR_USERNAME,advisor_password)
        ]:
            page.goto(origin+login)
            page.locator('input[name=username]').fill(user)
            page.locator('input[name=password]').fill(password)
            page.locator('form button').click()
        manager.goto(origin+'/admin/student-accounts')
        surname = 'Fixture' + (secrets.token_hex(4) if pilot else '')
        for field,val in [('first_name','Student'),('last_name',surname),('grade','9')]:
            manager.locator(f'input[name={field}]').fill(val)
        manager.locator('form button').click()
        manager.locator('bdi').first.wait_for()
        code,temporary=manager.locator('bdi').all_text_contents()
        manager.locator("a[href$='/reports']").click()
        reports=manager.url
        student_id=reports.split('/')[-2]
        if not pilot:
            profile=manager.locator("form[action$='/curriculum']")
            profile.locator('[name=grade]').fill("۱۰")
            profile.locator('[name=track]').fill("تجربی")
            profile.locator("button").click()
            assert profile.locator('[name=grade]').input_value()=="۱۰"
            assert profile.locator('[name=track]').input_value()=="تجربی"
        assign=manager.locator("form[action$='/assign-counselor']")
        if pilot:
            option = assign.locator('select option').filter(has_text='مشاور ساختگی Staging')
            counselor_id = option.get_attribute('value', timeout=5000)
            assert counselor_id and counselor_id.isdigit()
        assign.locator('select').select_option(str(counselor_id))
        assign.locator('button').click()
        manager.goto(origin+'/admin/students?missing_reports=true')
        assert manager.get_by_text('Student ' + surname, exact=True).count()==1
        advisor.goto(origin+'/counselor?missing_reports=true')
        advisor.locator(f"a[href='/counselor/student/{student_id}']").first.click()
        portal=advisor.url
        plan=advisor.locator("form[action$='/plan']")
        plan.locator('[name=title]').fill('Synthetic weekly plan')
        plan.locator('[name=family_advice]').fill('Fixture family advice')
        from datetime import datetime
        now = datetime.now()
        day = ['دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه', 'شنبه', 'یکشنبه'][now.weekday()]
        end = f'{now.hour+1:02}:15' if now.hour < 23 else '23:59'
        matrix = advisor.locator('#weekMatrix')
        assert matrix.locator('thead th').count()==7 and matrix.locator('tbody button').count()==28
        advisor.locator('#moreRows').click()
        assert matrix.locator('tbody button').count()==35
        column=(now.weekday()+2)%7
        matrix.locator(f'[data-cell="{column}-1"]').click()
        editor=advisor.locator('#editLesson')
        def field(name):
            return editor.locator(f'[name={name}]')
        def pick(name,hour,minute):
            field(name+'Hour').select_option(str(hour))
            field(name+'Minute').select_option(str(minute))
        for name,value in dict(subject='ریاضی',topic='معادله',tests='۱۲',written='4',notes='Fixture notes').items():
            field(name).fill(value)
        assert field('startHour').locator('option').count() == 24
        assert field('endMinute').locator('option').count() == 60
        pick('start',16,10)
        pick('end',16,50)
        assert field('lengthMinutes').input_value() == '۴۰'
        for value in ('۶۰', '60'):
            field('lengthMinutes').fill(value)
            assert [field('end'+k).input_value() for k in ('Hour','Minute')]==['17','10']
        field('lengthMinutes').fill('۹۰۰')
        editor.get_by_text('ذخیره در جدول').click()
        assert 'همین روز' in advisor.locator('#weekError').inner_text()
        pick('start',now.hour,0)
        pick('end',*map(int,end.split(':')))
        editor.get_by_text('ذخیره در جدول').click()
        assert 'معادله' in matrix.inner_text()
        # Copy and move the draft across days, then publish only the original.
        matrix.locator(f'[data-cell="{column}-1"]').click()
        advisor.locator('#copyLesson').click()
        matrix.locator(f'[data-cell="{(column+1)%7}-2"]').click()
        editor.get_by_text('ذخیره در جدول').click()
        assert matrix.locator('button[data-state]').count()==2
        matrix.locator(f'[data-cell="{(column+1)%7}-2"]').click()
        advisor.locator('#moveLesson').click()
        matrix.locator(f'[data-cell="{(column+2)%7}-3"]').click()
        editor.get_by_text('ذخیره در جدول').click()
        matrix.locator(f'[data-cell="{(column+2)%7}-3"]').click()
        advisor.locator('#removeLesson').click()
        assert matrix.locator('button[data-state]').count()==1
        plan.locator('button').click()
        meeting=advisor.locator("form[action$='/meetings']").last
        meeting.locator('[name=starts]').fill('2099-12-05T16:30')
        meeting.locator('button').click()
        advisor.get_by_role('button',name='لغو جلسه').wait_for()
        composer=advisor.locator("form[action$='/messages']").first
        if not pilot:
            # Valid 16 kHz AAC/ADTS frames. Keep the two directions distinguishable.
            frame = base64.b64decode('//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==')
            (root/'coach.aac').write_bytes(frame*17)
            (root/'student.aac').write_bytes(frame*23)
            composer.locator('input[type=file]').set_input_files(root/'coach.aac')
        composer.locator('textarea').fill('Synthetic counselor message')
        composer.locator('button').click()
        (root/'account.json').write_text(json.dumps(dict(code=code,temporary=temporary,password=secrets.token_urlsafe(24))))
        with ExitStack() as flutter:
            proc = subprocess.Popen([
                'flutter', 'test', '--no-pub', '--reporter', 'expanded',
                '--dart-define=API_BASE_URL=' + origin, '--dart-define=FIXTURE_DIR=' + str(root),
                *(['--dart-define=STAGING_PILOT=true'] if pilot else ['--dart-define=APEX_PILOT=true','--dart-define=APEX_CONFERENCE_TOOLS=false']),
                'test/fixtures/advisor_cycle.dart',
            ], cwd=repo / 'mobile_app')
            def clean():
                if proc.poll() is None: proc.kill()
                proc.wait()
            flutter.callback(clean)
            def wait(name):
                end=time.monotonic()+130
                while not (root/name).exists():
                    if proc.poll() is not None or time.monotonic()>end: raise RuntimeError(f'Harness failed waiting for {name}')
                    time.sleep(.1)
            wait('stop-request')
            advisor.goto(portal)
            advisor.get_by_text('Synthetic student reply', exact=True).wait_for()
            advisor.get_by_text('خوانده شد', exact=True).wait_for()
            if not pilot:
                audio=advisor.locator("li[id^=message-]").filter(has_text="Synthetic student reply").locator("audio")
                assert audio.count()==1
                source = audio.get_attribute("src")
                assert source.startswith("/counselor/student/") and source.endswith("/audio")
                payload = advisor.evaluate("async path => Array.from(new Uint8Array(await (await fetch(path)).arrayBuffer()))", source)
                assert bytes(payload) == (root/'student.aac').read_bytes()
                print("PASS: synthetic AAC from the student recording UI reached the assigned browser inbox and vice versa.",flush=True)
            advisor.get_by_role('button', name='خواندم',exact=True).click()
            if not pilot:
                stop()
                with socket.socket() as probe:
                    assert probe.connect_ex(('127.0.0.1',port))!=0
            (root/'offline').touch()
            wait('start-request')
            if not pilot:
                stop_final = start()
            (root/'online').touch()
            wait('report-synced')
            # Keep the original counselor tab open through the network outage.
            advisor.locator('#personalPlan').get_by_text('Fixture personal task',exact=True).wait_for(timeout=15000)
            advisor.locator('#weekMatrix button:is([data-state="partial"],[data-state="overdue"])').wait_for(timeout=15000)
            advisor.goto(portal)
            result = advisor.locator("tr").filter(has=advisor.locator("form[action$='/feedback']"))
            sheet = advisor.locator('#weekMatrix')
            assert sheet.locator('button:is([data-state="partial"],[data-state="overdue"])').count()==1
            assert '٪' in sheet.locator('button[data-state]').first.inner_text()
            assert '۳ از ۴ تشریحی' in sheet.locator('tfoot tr').first.inner_text()
            assert '۶ از ۱۲ تست' in sheet.locator('tfoot tr').last.inner_text()
            assert '۳۱ از' in sheet.inner_text() and '۶ از ۱۲' in sheet.inner_text() and '۳ از ۴' in sheet.inner_text()
            advisor.locator('#personalPlan').get_by_text('Fixture personal task',exact=True).wait_for(timeout=15000)
            assert result.count() == 1
            assert result.locator('td').nth(3).inner_text() == '31'
            form=advisor.locator("form[action$='/feedback']")
            form.locator('textarea').fill('Fixture teacher feedback')
            form.locator('button').click()
            (root/'feedback-issued').touch()
            assert proc.wait(timeout=45)==0
            manager.goto(reports)
            assert manager.get_by_text('ریاضی',exact=True).count()==1
            for page, listing in [(advisor,'/counselor'),(manager,'/admin/students')]:
                page.goto(origin+listing)
                link = page.locator(f"a[href='/counselor/student/{student_id}'], a[href='/admin/student/{student_id}']")
                row = page.locator('tr').filter(has=link)
                assert row.get_by_text('31 دقیقه از شنبه',exact=True).count()==1
                assert row.get_by_text('1 گزارش · 31 دقیقه',exact=True).count()==1
                page.goto(origin+listing+'?missing_reports=true')
                assert link.count()==0
        if pilot:
            print(f"PASS: {origin}, manager enrollment, counselor assignment, weekly plan, "
                  "Flutter login, two-way messages, device outage, sync of one 31-minute report "
                  "(6 tests, 3 written), both portals and student feedback.")
            return
        stop_final()
        with socket.socket() as probe:
            assert probe.connect_ex(('127.0.0.1', port)) != 0
        print('PASS: independent Flutter client, two-way messages, published plan and receipt, stopped TLS server, restored session, queued report, reconnect and one admin report.')


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--railway-pilot", action="store_true", help="Only for the approved temporary staging deployment")
    run(parser.parse_args().railway_pilot)
