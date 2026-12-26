#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
echo "=== <dir> 条目 ==="
$ADB -s $SER shell run-as org.gtk.vclspike cat files/etc/fonts/fonts.conf 2>&1 | grep -n "dir" | head -20
echo "=== 用 fc-list 之类不可行，改看 conf.d 数量 ==="
$ADB -s $SER shell run-as org.gtk.vclspike ls files/etc/fonts/conf.d 2>&1 | wc -l
