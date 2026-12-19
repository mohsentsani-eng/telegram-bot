#!/usr/bin/env bash
set -Eeuo pipefail
pkg=ir.taranomhamdeli.taranom_hamdeli

report_failure() {
  echo "Upgrade check failed at line $1: $2" >&2
  adb shell dumpsys activity exit-info "$pkg" >&2
  adb logcat -d -b crash -t 150 >&2
  adb logcat -d -t 2500 'ActivityManager:I' 'ActivityTaskManager:I' 'flutter:V' 'lmkd:V' '*:S' | tail -150 >&2
}
trap 'report_failure "$LINENO" "$BASH_COMMAND"' ERR

check_app_started() {
  adb shell am start -W -n "$pkg/.MainActivity"
  # Allow the emulator to finish cold startup before checking that the app remains running.
  for _ in {1..10}; do
    if adb shell pidof "$pkg"; then
      sleep 4
      adb shell pidof "$pkg"
      return
    fi
    sleep 2
  done
  return 1
}

test "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" = 36
test "$(adb shell getconf PAGE_SIZE | tr -d '\r')" = 16384
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
code=86
apk="release55/app-debug.apk"
adb install "$apk"
adb shell dumpsys package "$pkg" | grep -E "^[[:space:]]*versionCode=$code([[:space:]]|$)"
adb shell am start -W -n "$pkg/.MainActivity"
adb shell am force-stop "$pkg"
adb shell run-as "$pkg" mkdir -p shared_prefs
prefs=shared_prefs/FlutterSharedPreferences.xml
export APEX_DEVICE_NOW="$(adb shell date +%s | tr -d '\r')"
python3 - <<'PYDATA' | adb shell "run-as $pkg sh -c 'cat > $prefs'"
import json
import os
from datetime import datetime, timedelta, timezone
from xml.etree import ElementTree as ET

prefs = ET.Element("map")
data = {
    "studentName": "Apex Fixture",
    "studentGrade": "۱۰",
    "studentTrack": "تجربی",
    "tasks": [
        {"title": f"Synthetic task {i}", "date": "2026-11-29",
         "plannedMinutes": 35, "priority": 2, "done": i == 1}
        for i in range(1, 3)
    ],
    "reports": [
        {"subject": f"Synthetic subject {i}", "date": "2026-11-29",
         "minutes": 45, "tests": i, "satisfaction": 7, "mood": 3,
         "stress": 2, "note": ""}
        for i in range(1, 13)
    ],
}
# Four separate plan slots have a phase due in the same minute during screen-off.
due = datetime.fromtimestamp(int(os.environ["APEX_DEVICE_NOW"]), timezone.utc).replace(second=0, microsecond=0) + timedelta(minutes=3)
# Keep mismatched v53 records in storage while excluding their scheduled alarms.
for old_id, title in [('old-science', 'علوم عمومی'), ('old-social', 'مطالعات اجتماعی')]:
    start = due + timedelta(minutes=45)
    data['tasks'].append(dict(id=old_id, title=title, date=start.date().isoformat(),
                              startMinute=start.hour*60 + start.minute, plannedMinutes=25, done=False))
for name in ('A','B'):
    data['tasks'].append(dict(title='Untimed '+name, date=(due+timedelta(days=2)).date().isoformat(),
                              plannedMinutes=15, done=False))
for phase, delta, duration in [("before",15,25),("start",0,25),("late",-3,25),("end",-8,8)]:
    start = due + timedelta(minutes=delta)
    data["tasks"].append(dict(id=phase, title="Synthetic " + phase, date=start.date().isoformat(),
                              startMinute=start.hour*60 + start.minute, plannedMinutes=duration, done=False))
ET.SubElement(prefs, "string", name="flutter.apex360_offline_v1").text = json.dumps(data)
ET.SubElement(prefs, "string", name="flutter.apex360_focus_v1_personal").text = json.dumps(
    {"total": 300, "paused": 145, "endsAt": None}
)
ET.SubElement(prefs, "boolean", name="flutter.apex360_dark_mode", value="false")
print('<?xml version="1.0" encoding="utf-8"?>')
print(ET.tostring(prefs, encoding="unicode"))
PYDATA
# Synthetic sound and non-default lead, delay and review time, checked after upgrade.
printf '%s' '<map><string name="sound">persian</string><int name="before" value="15"/><int name="late" value="3"/><int name="reviewHour" value="19"/></map>' | adb shell "run-as $pkg sh -c 'cat > shared_prefs/apex_plan_alarm.xml'"
before=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
adb install -r current/app-release.apk
package_info=$(adb shell dumpsys package "$pkg")
grep -E '^[[:space:]]*versionCode=87([[:space:]]|$)' <<< "$package_info"
grep -E '^[[:space:]]*versionName=0\.56\.0[[:space:]]*$' <<< "$package_info"
check_app_started
# This is a throwaway Google APIs AVD, never a handset. Keep the APK non-debuggable.
[[ "$(adb get-serialno)" == emulator-* ]]
adb root
adb wait-for-device
test "$(adb shell id -u | tr -d '\r')" = 0
after=$(adb exec-out cat "/data/user/0/$pkg/$prefs" | sha256sum)
test "$before" = "$after"
echo "Upgrade from code $code preserved the synthetic offline record."
if downgrade=$(adb install -r "$apk" 2>&1); then
    echo "Android unexpectedly installed build $code over build 87." >&2
    exit 1
fi
printf "%s\n" "$downgrade"
grep -Fq 'INSTALL_FAILED_VERSION_DOWNGRADE' <<< "$downgrade"
python3 tools/mobile_verify_focus.py
adb uninstall "$pkg"
adb install current/app-release.apk
check_app_started
echo "Clean installation and offline launch succeeded."

"$RUNNER_TEMP/conference/bin/python" tools/mobile_verify_conference.py
