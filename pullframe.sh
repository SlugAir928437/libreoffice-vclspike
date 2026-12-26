#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
DEST=/mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01
$ADB -s $SER exec-out run-as org.gtk.vclspike cat cache/vcl_paint.png > "$DEST/vcl_paint.png"
ls -l "$DEST/vcl_paint.png"
file "$DEST/vcl_paint.png" 2>/dev/null || true
