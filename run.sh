#!/bin/bash
# 安装并运行 VCL demo，抓 logcat
ADB=/home/huang/Android/sdk/platform-tools/adb
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk

$ADB connect 192.168.0.189:5555 >/dev/null 2>&1
$ADB devices
$ADB install -r "$APK" || exit 1
$ADB logcat -c
$ADB shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity
sleep 15
$ADB logcat -d > /home/huang/vclspike-logcat.txt
echo "=== VclSpike / GTK / vcl ==="
grep -aE "VclSpike|GTK Runtime|vcl|CRITICAL|WARNING|FATAL|SIGSEGV|backtrace" /home/huang/vclspike-logcat.txt | tail -80
