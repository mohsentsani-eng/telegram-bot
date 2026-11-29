#!/usr/bin/env bash
set -euo pipefail
pkg=ir.taranomhamdeli.taranom_hamdeli
adb install previous/app-debug.apk
adb shell am start -W -n "$pkg/.MainActivity"
adb shell am force-stop "$pkg"
adb shell run-as "$pkg" mkdir -p shared_prefs
prefs=shared_prefs/FlutterSharedPreferences.xml
adb shell "run-as $pkg sh -c 'cat > $prefs'" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<map><string name="flutter.apex360_offline_v1">{"studentName":"Apex Fixture","studentGrade":"9","studentTrack":"","tasks":[],"reports":[]}</string></map>
XML
before=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
adb install -r current/app-debug.apk
adb shell dumpsys package "$pkg" | grep -F 'versionName=0.25.0'
adb shell am start -W -n "$pkg/.MainActivity"
sleep 4
adb shell pidof "$pkg"
after=$(adb exec-out run-as "$pkg" cat "$prefs" | sha256sum)
test "$before" = "$after"
