#!/bin/bash
# 安装最新 APK 并在真机运行，抓取 logcat
ADB=/home/huang/Android/sdk/platform-tools/adb
APK=/mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01/vclspike-debug.apk
OUT=/home/huang/vclspike-logcat.txt

$ADB connect 192.168.0.189:5555 2>&1 | tail -2
$ADB devices
$ADB install -r "$APK" 2>&1 | tail -3
$ADB logcat -c
$ADB shell am force-stop org.gtk.vclspike
$ADB shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity 2>&1 | tail -3
sleep 15
$ADB logcat -d > "$OUT"
echo "=== 日志行数: $(wc -l < $OUT)"
echo "=== 过滤输出 ==="
grep -aE "VclSpike|DEBUG   :|Abort message|backtrace|signal|Cause:" "$OUT" | head -120
