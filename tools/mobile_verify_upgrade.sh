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
for code in 60 61 62 63 64 65 66 67 68 69 70 71 72; do
  apk="release$((code - 30))/app-x86_64-debug.apk"
  adb install "$apk"
  adb shell dumpsys package "$pkg" | grep -E "^[[:space:]]*versionCode=$code([[:space:]]|$)"
  adb shell am start -W -n "$pkg/.MainActivity"
  adb shell am force-stop "$pkg"
  adb shell run-as "$pkg" mkdir -p shared_prefs
  prefs=shared_prefs/FlutterSharedPreferences.xml
  python3 - <<'PYDATA' | adb shell "run-as $pkg sh -c 'cat > $prefs'"
import json
from xml.etree import ElementTree as ET

prefs = ET.Element("map")
data = {
    "studentName": "Apex Fixture",
    "studentGrade": "9",
    "studentTrack": "",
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
ET.SubElement(prefs, "string", name="flutter.apex360_offline_v1").text = json.dumps(data)
ET.SubElement(prefs, "string", name="flutter.apex360_focus_v1_personal").text = json.dumps(
    {"total": 300, "paused": 145, "endsAt": None}
)
ET.SubElement(prefs, "boolean", name="flutter.apex360_dark_mode", value="false")
print('<?xml version="1.0" encoding="utf-8"?>')
print(ET.tostring(prefs, encoding="unicode"))
PYDATA
  before=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
  adb install -r current/app-debug.apk
  package_info=$(adb shell dumpsys package "$pkg")
  grep -E '^[[:space:]]*versionCode=73([[:space:]]|$)' <<< "$package_info"
  grep -E '^[[:space:]]*versionName=0\.42\.0[[:space:]]*$' <<< "$package_info"
  check_app_started
  after=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
  test "$before" = "$after"
  echo "Upgrade from code $code preserved the synthetic offline record."
  if downgrade=$(adb install -r "$apk" 2>&1); then
    echo "Android unexpectedly installed build $code over build 73." >&2
    exit 1
  fi
  printf "%s\n" "$downgrade"
  grep -Fq 'INSTALL_FAILED_VERSION_DOWNGRADE' <<< "$downgrade"
  if [[ "$code" == 72 ]]; then
    python3 tools/mobile_verify_focus.py
  fi
  adb uninstall "$pkg"
done
adb install current/app-debug.apk
check_app_started
echo "Clean installation and offline launch succeeded."
