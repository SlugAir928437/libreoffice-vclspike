#!/bin/bash
# 直接安装刚构建的 APK 并抓 logcat
ADB=/home/huang/Android/sdk/platform-tools/adb
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk
OUT=/home/huang/vclspike-logcat.txt

$ADB connect 192.168.0.189:5555 >/dev/null 2>&1
$ADB install -r "$APK" 2>&1 | tail -2
$ADB logcat -c
$ADB shell am force-stop org.gtk.vclspike
$ADB shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity 2>&1 | tail -2
sleep 12
$ADB logcat -d > "$OUT"
echo "=== VclSpike / 崩溃 ==="
grep -aE "VclSpike|Abort message|signal 1|Cause:|#0[0-9] pc" "$OUT" | head -60
