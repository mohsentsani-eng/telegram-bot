#!/usr/bin/env bash
set -euo pipefail
pkg=ir.taranomhamdeli.taranom_hamdeli
test "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" = 36
test "$(adb shell getconf PAGE_SIZE | tr -d '\r')" = 16384
echo 'Device check: Android API 36, 16 KB pages.'
adb install previous/app-debug.apk
adb shell dumpsys package "$pkg" | grep -E '^[[:space:]]*versionCode=49([[:space:]]|$)'
adb shell am start -W -n "$pkg/.MainActivity"
adb shell am force-stop "$pkg"
adb shell run-as "$pkg" mkdir -p shared_prefs
prefs=shared_prefs/FlutterSharedPreferences.xml
adb shell "run-as $pkg sh -c 'cat > $prefs'" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<map><string name="flutter.apex360_offline_v1">{"studentName":"Apex Fixture","studentGrade":"9","studentTrack":"","tasks":[{"title":"Synthetic task","date":"2026-11-29","plannedMinutes":35,"priority":2,"done":false}],"reports":[{"subject":"Synthetic subject","date":"2026-11-29","minutes":45,"tests":12,"satisfaction":7,"mood":3,"stress":2,"note":""}]}</string></map>
XML
original=$(adb exec-out run-as "$pkg" cat "$prefs")
grep -Fq 'Synthetic subject' <<< "$original"
adb install -r middle/app-debug.apk
adb shell dumpsys package "$pkg" | grep -E '^[[:space:]]*versionCode=50([[:space:]]|$)'
test "$original" = "$(adb exec-out run-as "$pkg" cat "$prefs")"
# Include the highest previously published version without launching its staging build.
adb install -r recent/app-debug.apk
adb shell dumpsys package "$pkg" | grep -E '^[[:space:]]*versionCode=54([[:space:]]|$)'
test "$original" = "$(adb exec-out run-as "$pkg" cat "$prefs")"

if downgrade=$(adb install -r middle/app-debug.apk 2>&1); then
    echo 'Unexpectedly installed a lower version code.'
    exit 1
fi
printf '%s\n' "$downgrade"
grep -Fq 'INSTALL_FAILED_VERSION_DOWNGRADE' <<< "$downgrade"

adb install -r current/app-x86_64-debug.apk
package_info=$(adb shell dumpsys package "$pkg")
grep -E '^[[:space:]]*versionCode=55([[:space:]]|$)' <<< "$package_info"
grep -E '^[[:space:]]*versionName=0\.22\.1[[:space:]]*$' <<< "$package_info"
adb shell am start -W -n "$pkg/.MainActivity"
sleep 4
adb shell pidof "$pkg"
updated=$(adb exec-out run-as "$pkg" cat "$prefs")
test "$original" = "$updated"
echo 'Android upgraded from 49 through 50 and 54 to 55 and preserved the synthetic study record.'
