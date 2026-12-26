#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
for pc in 0x294d7dc 0x294dddc 0x29a0fe4 0x297431c 0x2973bfc 0x2973b08 0x29744e4 0x2974498 0x2974048 0x2be95b8 0x2be98b8 0x2bf1640 0x2bf08a4 0x2bf09b4 0x2aaa960 0x288dc14 0x2885ce0 0x2885294 0x288328c 0x296f26c 0x29df0d4; do
    echo -n "$pc -> "
    $NDKBIN/llvm-addr2line -f -C -e "$SO" "$pc" | paste -sd' | '
done
