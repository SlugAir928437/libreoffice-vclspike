#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
$ADB shell screencap -p /sdcard/vclspike.png
$ADB pull /sdcard/vclspike.png /mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01/vclspike-shot.png 2>&1 | tail -1
ls -l /mnt/c/Users/Huang/Documents/Trae-CN/temp_20261212_01/vclspike-shot.png
