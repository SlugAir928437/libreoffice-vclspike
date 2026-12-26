#!/bin/bash
# 用法: font_test.sh <family>
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
FONT=$1
OUT=/home/huang/vclspike-logcat-font.txt

$ADB -s $SER shell setprop debug.vclspike.scene text
$ADB -s $SER shell setprop debug.vclspike.font "$FONT"
$ADB -s $SER logcat -c
$ADB -s $SER shell am force-stop org.gtk.vclspike
$ADB -s $SER shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity >/dev/null 2>&1
sleep 12
$ADB -s $SER logcat -d > "$OUT"
echo "=== font=$FONT ==="
grep -aE "forced font|label font|VclText|TriggerPaintEvent done|src_status" "$OUT" | tail -8
