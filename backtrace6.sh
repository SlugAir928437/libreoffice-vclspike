#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
for pc in 0x2960430 0x297c958 0x297cc9c 0x2974b04 0x2bfab5c 0x28709d4; do
    echo "=== $pc ==="
    $NDKBIN/llvm-addr2line -f -C -i -e "$SO" "$pc" | head -14
done
