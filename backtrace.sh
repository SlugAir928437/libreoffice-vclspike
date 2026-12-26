#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
for pc in 0x28ce410 0x28ce944 0x28c8648 0x28ca1a0 0x28c8cac 0x28c9334 0x2bfbf2c 0x2bfbac0 0x2bfbc3c 0x2bfaafc 0x28703a8; do
    echo -n "$pc -> "
    $NDKBIN/llvm-addr2line -f -C -e "$SO" "$pc" | paste -sd' | '
done
