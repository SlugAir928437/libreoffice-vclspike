#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
for pc in 0x33fda40 0x33fd508 0x33fd3b0 0x341763c 0x3417618 0x294d87c 0x294de7c 0x2960c74 0x29603e8 0x29d5074 0x29d4f14 0x28839c0 0x296e048 0x296e2b8 0x29df374 0x29df204 0x29df4d0 0x2870e64; do
    echo "=== $pc ==="
    $NDKBIN/llvm-addr2line -f -C -i -e "$SO" "$pc" | head -14
done
