#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
echo "=== app files/etc 树 ==="
$ADB -s $SER shell run-as org.gtk.vclspike ls -R files/etc 2>&1 | head -20
echo "=== fonts.conf 内容 ==="
$ADB -s $SER shell run-as org.gtk.vclspike cat files/etc/fonts/fonts.conf 2>&1 | head -20
echo "=== /system/fonts 抽样 ==="
$ADB -s $SER shell ls /system/fonts | head -8
