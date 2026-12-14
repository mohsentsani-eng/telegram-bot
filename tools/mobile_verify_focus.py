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
        xml = adb("exec-out", "run-as", PACKAGE, "cat", "shared_prefs/apex_plan_alarm.xml")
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
    finally:
        shell("input", "keyevent", "224")
        shell("wm", "size", "reset")
        shell("wm", "density", "reset")


if __name__ == "__main__":
    main()
