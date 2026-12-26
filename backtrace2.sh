#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== abort message ==="
grep -aE "Abort message|assert|Assertion|terminating|what\(\)|SIGABRT" /home/huang/vclspike-logcat.txt | tail -10
for pc in 0x33fd4ec 0x33fcfb4 0x33fce5c 0x34170e8 0x34170c4 0x294d71c 0x294dd1c 0x2be9b08 0x2d28354; do
    echo -n "$pc -> "
    $NDKBIN/llvm-addr2line -f -C -e "$SO" "$pc" | paste -sd' | '
done
