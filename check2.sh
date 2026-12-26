#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
OUT=/home/huang/vclspike-logcat.txt
echo "=== 进程状态 ==="
$ADB shell pidof org.gtk.vclspike
echo "=== 关键日志（GTK/VclSpike/异常） ==="
grep -aE "VclSpike|GTK|Claiming|Spawning|Fatal|JNI DETECTED|WARNING|CRITICAL" "$OUT" | grep -v "runtime.cc" | tail -40
echo "=== 当前前台 Activity ==="
$ADB shell dumpsys activity activities | grep -a "mResumedActivity\|topResumedActivity" | head -3
