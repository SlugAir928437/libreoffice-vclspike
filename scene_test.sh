#!/bin/bash
# 用法: scene_test.sh <none|text|button|both>
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
APK=/home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk
SCENE=${1:-both}
OUT=/home/huang/vclspike-logcat-$SCENE.txt
DEST=/mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01

if [ "$2" != "nofirst" ]; then
  $ADB -s $SER install -r "$APK" 2>&1 | tail -1
fi
$ADB -s $SER shell setprop debug.vclspike.scene "$SCENE"
$ADB -s $SER logcat -c
$ADB -s $SER shell am force-stop org.gtk.vclspike
$ADB -s $SER shell am start -n org.gtk.vclspike/org.gtk.android.ToplevelActivity >/dev/null 2>&1
sleep 13
$ADB -s $SER logcat -d > "$OUT"
echo "=== scene=$SCENE ==="
grep -aE "scene=|AllocateFrame|TriggerPaintEvent done|entry: cr_status|DrawingAreaDraw done" "$OUT" | tail -12
$ADB -s $SER exec-out screencap -p > "$DEST/shot-$SCENE.png"
