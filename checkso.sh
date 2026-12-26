#!/bin/bash
B=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
$B/llvm-nm /home/huang/vclspike/libvclspike.so 2>/dev/null | grep -i 'cairoSelfTest' | head -3
echo "--- strings check ---"
strings /home/huang/vclspike/libvclspike.so | grep -c 'Hello cairo'
echo "--- apk so ---"
cd /tmp && rm -rf apkcheck && mkdir apkcheck && cd apkcheck && unzip -o -q /home/huang/vclspike/android/app/build/outputs/apk/debug/app-debug.apk 'lib/arm64-v8a/libvclspike.so' && ls -l lib/arm64-v8a/libvclspike.so && strings lib/arm64-v8a/libvclspike.so | grep -c 'Hello cairo'
