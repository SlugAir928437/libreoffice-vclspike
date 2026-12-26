#!/bin/bash
set -e
cd /home/huang/vclspike
bash assemble.sh > /tmp/assemble.out 2>&1 || { echo ASSEMBLE_FAIL; tail -60 /tmp/assemble.out; exit 1; }
if grep -q ' error: ' /tmp/assemble.out; then
  echo COMPILE_ERRORS
  grep -n ' error: ' /tmp/assemble.out | head -20
  exit 1
fi
echo ASSEMBLE_OK
rm -f android/app/build/outputs/apk/debug/app-debug.apk
bash build_apk.sh > /tmp/apk.out 2>&1 || { echo APK_FAIL; tail -40 /tmp/apk.out; exit 1; }
ls -l android/app/build/outputs/apk/debug/app-debug.apk
echo APK_OK
