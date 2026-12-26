#!/bin/bash
echo "=== JNI / abort 相关 ==="
grep -an "JNI\|Abort message\|FATAL\|Fatal\|VclSpike\|GTK Runtime\|gdk_android\|CheckJNI" /home/huang/vclspike-logcat.txt | grep -v "runtime.cc:675" | head -40
echo
echo "=== 崩溃前 30 行（不过滤 runtime.cc 之外的） ==="
grep -an "runtime.cc:675" /home/huang/vclspike-logcat.txt | head -1
