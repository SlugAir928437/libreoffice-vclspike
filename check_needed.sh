#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
echo "=== NEEDED ==="
$NDKBIN/llvm-readelf -d /home/huang/vclspike/libvclspike.so | grep NEEDED | sed 's/.*\[//;s/\]//' | sort > /tmp/needed.txt
cat /tmp/needed.txt
echo "=== jniLibs ==="
ls /home/huang/gtk4-android-spike/app/src/main/jniLibs/arm64-v8a/ 2>/dev/null | head -40
echo "=== missing from jniLibs ==="
for l in $(cat /tmp/needed.txt); do
    case "$l" in libc.so|libm.so|libdl.so|liblog.so|libandroid.so|libGLESv2.so|libjnigraphics.so|libz.so) continue;; esac
    [ -e "/home/huang/gtk4-android-spike/app/src/main/jniLibs/arm64-v8a/$l" ] || echo "MISSING: $l"
done
