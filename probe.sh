#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk
OUT=/home/huang/vclspike-logcat-font.txt

$ADB -s $SER install -r "$APK" 2>&1 | tail -1
$ADB -s $SER shell setprop debug.vclspike.scene text
$ADB -s $SER logcat -c
$ADB -s $SER shell am force-stop org.gtk.vclspike
$ADB -s $SER shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity >/dev/null 2>&1
sleep 13
$ADB -s $SER logcat -d > "$OUT"
grep -aE "cairo self-test|ft face|after set_font_face|text render failed" "$OUT" | head -12
