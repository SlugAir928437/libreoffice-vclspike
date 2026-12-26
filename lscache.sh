#!/bin/bash
ADB=/home/huang/Android/sdk/platform-tools/adb
SER=192.168.0.164:5555
$ADB -s $SER shell run-as org.gtk.vclspike ls -l cache 2>&1 | head -10
