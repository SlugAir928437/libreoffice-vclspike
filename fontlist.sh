#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
echo "=== Roboto / MiSans / Noto ==="
$ADB -s $SER shell ls /system/fonts | grep -i -E 'roboto|misans|noto' | head -12
echo "=== MiClock Tibetan 是否存在 ==="
$ADB -s $SER shell ls /system/fonts | grep -i 'miclock' | head -5
