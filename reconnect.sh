#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
$ADB disconnect >/dev/null 2>&1
sleep 1
$ADB connect 192.168.0.189:5555
sleep 3
$ADB devices
