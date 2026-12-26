#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk
OUT=/home/huang/vclspike-logcat-selftest.txt

echo "APK: $(ls -l $APK | awk '{print $5, $6, $7, $8}')"
$ADB -s $SER uninstall org.gtk.vclspike >/dev/null 2>&1
$ADB -s $SER install "$APK" 2>&1 | tail -1
$ADB -s $SER shell setprop debug.vclspike.scene text
$ADB -s $SER logcat -c
$ADB -s $SER shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity >/dev/null 2>&1
sleep 13
$ADB -s $SER logcat -d > "$OUT"
grep -a 'cairo self-test' "$OUT" | head -4
echo "--- png ---"
$ADB -s $SER shell run-as org.gtk.vclspike ls -l cache 2>&1 | head -5
