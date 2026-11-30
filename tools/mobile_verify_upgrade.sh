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
for source in previous companion release26; do
  if [ "$source" = previous ]; then
    apk=previous/app-debug.apk
    code=54
  elif [ "$source" = companion ]; then
    apk=companion/app-x86_64-debug.apk
    code=55
  else
    apk=release26/app-x86_64-debug.apk
    code=56
  fi
  adb install "$apk"
  adb shell dumpsys package "$pkg" | grep -E "^[[:space:]]*versionCode=$code([[:space:]]|$)"
  adb shell am start -W -n "$pkg/.MainActivity"
  adb shell am force-stop "$pkg"
  adb shell run-as "$pkg" mkdir -p shared_prefs
  prefs=shared_prefs/FlutterSharedPreferences.xml
  adb shell "run-as $pkg sh -c 'cat > $prefs'" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<map><string name="flutter.apex360_offline_v1">{"studentName":"Apex Fixture","studentGrade":"9","studentTrack":"","tasks":[{"title":"Synthetic task","date":"2026-11-29","plannedMinutes":35,"priority":2,"done":false}],"reports":[{"subject":"Synthetic subject","date":"2026-11-29","minutes":45,"tests":12,"satisfaction":7,"mood":3,"stress":2,"note":""}]}</string></map>
XML
  before=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
  adb install -r current/app-x86_64-debug.apk
  package_info=$(adb shell dumpsys package "$pkg")
  grep -E '^[[:space:]]*versionCode=57([[:space:]]|$)' <<< "$package_info"
  grep -E '^[[:space:]]*versionName=0\.27\.0[[:space:]]*$' <<< "$package_info"
  check_app_started
  after=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
  test "$before" = "$after"
  echo "Upgrade from code $code preserved the synthetic offline record."
  if downgrade=$(adb install -r "$apk" 2>&1); then
    echo "Android unexpectedly installed build $code over build 57." >&2
    exit 1
  fi
  printf "%s\n" "$downgrade"
  grep -Fq 'INSTALL_FAILED_VERSION_DOWNGRADE' <<< "$downgrade"
  adb uninstall "$pkg"
done
adb install current/app-x86_64-debug.apk
check_app_started
echo "Clean installation and offline launch succeeded."
