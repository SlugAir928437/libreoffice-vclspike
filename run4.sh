#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk
OUT=/home/huang/vclspike-logcat.txt
DEST=/mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01

$ADB -s $SER install -r "$APK" 2>&1 | tail -2
$ADB -s $SER logcat -c
$ADB -s $SER shell am force-stop org.gtk.vclspike
$ADB -s $SER shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity 2>&1 | tail -2
sleep 12
$ADB -s $SER logcat -d > "$OUT"
echo "=== VclPaint / VclSpike ==="
grep -aE "VclPaint|VclSpike|Fatal|signal 1|Abort message" "$OUT" | head -60
echo
echo "=== 导出 VCL 后台帧 ==="
$ADB -s $SER exec-out run-as org.gtk.vclspike cat files/cache/vcl_paint.png > "$DEST/vcl_paint.png" 2>/dev/null
ls -l "$DEST/vcl_paint.png" 2>/dev/null
echo "=== 导出屏幕 ==="
$ADB -s $SER exec-out screencap -p > "$DEST/vclspike-shot.png"
ls -l "$DEST/vclspike-shot.png"
