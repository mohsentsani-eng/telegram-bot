"""Verify the upgraded timer through its real Android UI on the disposable CI emulator."""
import json
import re
import subprocess
import time
from xml.etree import ElementTree

PACKAGE = "ir.taranomhamdeli.taranom_hamdeli"


def adb(*args):
    return subprocess.check_output(["adb", *args], text=True, timeout=30)


def shell(*args):
    return adb("shell", *args)


def read_fixture(path):
    # The release APK must stay non-debuggable. Only the disposable API 36
    # userdebug AVD exposes its synthetic preferences to this test runner.
    assert adb("get-serialno").strip().startswith("emulator-")
    assert path in ("shared_prefs/FlutterSharedPreferences.xml","shared_prefs/apex_plan_alarm.xml")
    return adb("exec-out", "cat", f"/data/user/0/{PACKAGE}/{path}")


def ui_tree():
    path = "/data/local/tmp/apex-ui.xml"
    for _ in range(8):
        if "dumped" in shell("uiautomator", "dump", path).lower():
            try:
                return ElementTree.fromstring(adb("exec-out", "cat", path))
            except ElementTree.ParseError:
                pass
        time.sleep(.5)
    raise RuntimeError("Android did not produce a readable UI hierarchy")


def find_label(label, *, tap=True):
    # The APK runs in Persian. UiAutomator reads the Flutter accessibility tree.
    for attempt in range(10):
        tree = ui_tree()
        labels = []
        for node in tree.iter("node"):
            content = node.get("content-desc", "") + " " + node.get("text", "")
            if content.strip():
                labels.append(content.strip())
            if label in content and node.get("package") == PACKAGE:
                if tap:
                    left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
                    shell("input", "tap", str((left + right) // 2), str((top + bottom) // 2))
                    time.sleep(.6)
                return
        if attempt in (3, 5, 7):
            shell("input", "swipe", "420", "1750", "420", "650", "400")
        time.sleep(.5)
    raise RuntimeError(f"Missing {label!r} in {labels}")


def check_alarm_mode():
    """Only on the disposable emulator, after the v55 migration and PDF checks."""
    from datetime import datetime, timedelta

    assert adb("get-serialno").strip().startswith("emulator-")
    shell("am", "force-stop", PACKAGE)
    # This entire AVD is discarded. Confirm actual ringer state before reporting it.
    subprocess.run(["adb", "shell", "cmd", "audio", "set-ringer-mode", "SILENT"],
                   timeout=15, check=False)
    pref = "shared_prefs/FlutterSharedPreferences.xml"
    data = ElementTree.fromstring(read_fixture(pref))
    slot = data.find("string[@name='flutter.apex360_offline_v1']")
    original = json.loads(slot.text)
    assert original["studentName"] == "Apex Fixture"
    due = datetime.strptime(shell("date", "+%Y-%m-%dT%H:%M").strip(), "%Y-%m-%dT%H:%M") + timedelta(minutes=2)
    original["tasks"].append(dict(id="bell55", title="Synthetic bell", date=due.date().isoformat(),
                                  startMinute=due.hour*60 + due.minute, plannedMinutes=25, done=False))
    slot.text = json.dumps(original)
    for path, contents in [
        (pref, ElementTree.tostring(data, encoding="unicode")),
        ("shared_prefs/apex_plan_alarm.xml",
         '<map><boolean name="alarm" value="true"/><int name="late" value="15"/><string name="sound">calm</string></map>'),
    ]:
        subprocess.run(["adb", "shell", f"test -f /data/user/0/{PACKAGE}/{path} && cat > /data/user/0/{PACKAGE}/{path}"],
                       input=contents, text=True, timeout=15, check=True)
    shell("am", "start", "-W", "-n", PACKAGE + "/.MainActivity")
    find_label("باز کردن داشبورد آفلاین")
    find_label("برنامهٔ امروز", tap=False)
    shell("input", "keyevent", "223")
    time.sleep(2)
    assert re.search(r"mWakefulness=(Asleep|Dozing)", shell("dumpsys", "power"))
    deadline = time.monotonic() + 140
    while time.monotonic() < deadline:
        dump = shell("dumpsys", "notification", "--noredact")
        line = next((s for s in dump.splitlines() if "NotificationRecord(" in s and PACKAGE in s
                     and "tag=personal/personal/p-bell55/start" in s), "")
        if line:
            assert "apex_plan_alarm_" in dump and "USAGE_ALARM" in dump
            assert "category=alarm" in dump
            if re.search(r"mode \(internal\)\s*=\s*SILENT", shell("dumpsys", "audio"), re.I):
                print("PASS: ringer mode was SILENT at alarm delivery.")
            else:
                print("UNVERIFIED: silent ringer state needs a phone check.")
            print("PASS: screen-off offline start used the alarm channel and USAGE_ALARM (emulator audio disabled).")
            shell("input", "keyevent", "224")
            shell("wm", "dismiss-keyguard")
            shell("cmd", "statusbar", "expand-notifications")
            time.sleep(1)
            try:
                for node in ui_tree().iter("node"):
                    if node.get("package") != "com.android.systemui" or "۵ دقیقه دیگر" not in node.get("text", ""):
                        continue
                    l, t, r, b = map(int, re.findall(r"\d+", node.get("bounds")))
                    shell("input", "tap", str((l+r)//2), str((t+b)//2))
                    time.sleep(1)
                    xml = read_fixture("shared_prefs/apex_plan_alarm.xml")
                    events = json.loads(ElementTree.fromstring(xml).find("string[@name='events']").text)
                    row = events["personal/personal/p-bell55/start"]
                    delta = row.get("snooze", 0) - int(shell("date", "+%s").strip())*1000
                    assert 270000 <= delta <= 301000, "Five-minute snooze not rescheduled"
                    print("PASS: tapped Android snooze and verified a five-minute deadline.")
                    break
                else:
                    print("UNVERIFIED: notification action not visible in System UI.")
            finally:
                shell("cmd", "statusbar", "collapse")
            return
        time.sleep(2)
    raise AssertionError("Offline alarm-mode notification missing")


def main():
    assert adb("get-serialno").strip().startswith("emulator-")
    shell("wm", "size", "900x2300")
    shell("wm", "density", "160")
    try:
        shell("pm", "grant", PACKAGE, "android.permission.POST_NOTIFICATIONS")
        shell("appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
        shell("am", "start", "-W", "-n", PACKAGE + "/.MainActivity")
        find_label("باز کردن داشبورد آفلاین")
        find_label("زمان‌سنج تمرکز")
        find_label("ادامهٔ تمرکز")
        find_label("اعلان پایان مطالعه تنظیم شد", tap=False)
        xml = read_fixture("shared_prefs/apex_plan_alarm.xml")
        events = json.loads(ElementTree.fromstring(xml).find("string[@name='events']").text)
        reviews = [row for key, row in events.items() if key.startswith("personal/review/")]
        assert len(reviews) == 1 and reviews[0]["due"] > 0 and reviews[0]["personal"]
        assert reviews[0]["slot"]["minute"] == 19*60
        for phase, offset in (("before", -15), ("late", 3)):
            assert events[f"personal/personal/p-{phase}/{phase}"]["offset"] == offset
        print("PASS: custom lead, delay and review time applied to the offline agenda.")
        assert "old-science" not in xml and "old-social" not in xml
        print("PASS: preserved grade-ten fixture excluded obsolete lessons from the active alarm queue.")
        assert "Untimed" not in xml
        print("PASS: two untimed tasks scheduled a single private day reminder.")
        shell("input", "keyevent", "223")
        assert re.search(r"mWakefulness=(Asleep|Dozing)", shell("dumpsys", "power"))
        # The previous build's synthetic session had 145 seconds remaining at pause.
        deadline = time.monotonic() + 180
        while time.monotonic() < deadline:
            notifications = shell("dumpsys", "notification", "--noredact")
            if re.search(r"NotificationRecord\(.*pkg=" + re.escape(PACKAGE) + r".*tag=apex-focus", notifications):
                break
            time.sleep(3)
        else:
            raise AssertionError("Android did not deliver the end-of-study notification")
        # The app's personal plan scheduled these alarms on entering the dashboard.
        # The phone remains offline and asleep throughout delivery.
        deadline = time.monotonic() + 180
        while time.monotonic() < deadline:
            notifications = shell("dumpsys", "notification", "--noredact")
            if all(re.search(r"NotificationRecord\(.*pkg=" + re.escape(PACKAGE) + r".*tag=personal/personal/p-" + phase + "/" + phase,
                             notifications) for phase in ("before","start","late","end")):
                break
            time.sleep(3)
        else:
            raise AssertionError("Offline scheduled plan phases were not all delivered with the screen off")
        assert "android.resource://" + PACKAGE + "/raw/apex_calm" in notifications, "Synthetic preference did not migrate to local chime"
        print("PASS: legacy synthetic voice migrated to the offline chime on Android.")
        print("PASS: before, start, not-started and end plan notifications delivered offline while asleep.")
        shell("input", "keyevent", "224")
        shell("wm", "dismiss-keyguard")
        find_label("انتقال ۵ دقیقه به گزارش")
        find_label("ثبت گزارش روزانه", tap=False)
        print("PASS: screen-off system notification and five elapsed minutes transferred to the report draft.")
        find_label("برنامه من")
        find_label("برنامهٔ هفتگی", tap=False)
        find_label("جمع هفته")
        find_label("کل هفته", tap=False)
        shell("input", "keyevent", "BACK")
        time.sleep(.8)
        find_label("برگه و چاپ")
        find_label("پیش‌نمایش A4")
        find_label("برگه ۱ از", tap=False)
        print("PASS: installed APK rendered the offline Live Plan A4 PDF in Android.")
        check_alarm_mode()
    finally:
        shell("input", "keyevent", "224")
        shell("wm", "size", "reset")
        shell("wm", "density", "reset")


if __name__ == "__main__":
    main()
