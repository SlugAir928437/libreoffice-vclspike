#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
for pc in 0x2960430 0x2ab7094 0x2ab6ff0 0x2be61a4 0x2be5ffc 0x2be656c 0x2be89b8 0x2be8d14 0x2bf0aa4 0x2befd08 0x2befe18 0x2aa9dbc 0x288d8d4 0x28859a0 0x2884f54 0x2882f4c 0x296e3a8 0x29de530; do
    echo "=== $pc ==="
    $NDKBIN/llvm-addr2line -f -C -i -e "$SO" "$pc" | head -12
done
