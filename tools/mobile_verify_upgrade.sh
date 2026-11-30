#!/usr/bin/env bash
set -euo pipefail
pkg=ir.taranomhamdeli.taranom_hamdeli
test "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" = 36
test "$(adb shell getconf PAGE_SIZE | tr -d '\r')" = 16384
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
for source in previous companion; do
  if [ "$source" = previous ]; then
    apk=previous/app-debug.apk
    code=54
  else
    apk=companion/app-x86_64-debug.apk
    code=55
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
  grep -E '^[[:space:]]*versionCode=56([[:space:]]|$)' <<< "$package_info"
  grep -E '^[[:space:]]*versionName=0\.26\.0[[:space:]]*$' <<< "$package_info"
  adb shell am start -W -n "$pkg/.MainActivity"
  sleep 4
  adb shell pidof "$pkg"
  after=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
  test "$before" = "$after"
  downgrade=$(adb install -r "$apk" 2>&1) && exit 1
  grep -Fq 'INSTALL_FAILED_VERSION_DOWNGRADE' <<< "$downgrade"
  adb uninstall "$pkg"
done
adb install current/app-x86_64-debug.apk
adb shell am start -W -n "$pkg/.MainActivity"
sleep 4
adb shell pidof "$pkg"
