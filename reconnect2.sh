#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
$ADB kill-server >/dev/null 2>&1
sleep 1
$ADB start-server >/dev/null 2>&1
sleep 2
$ADB connect 192.168.0.189:5555
sleep 3
$ADB devices -l
