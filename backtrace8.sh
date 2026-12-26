#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== 崩溃块 ==="
awk '/F DEBUG.*\*\*\*/{f=1} f' /home/huang/vclspike-logcat.txt | grep -aE "Abort message|#0[0-9]|#1[0-9]" | head -30
echo
echo "=== 符号化 ==="
for pc in 0x33fcb04 0x33fc5cc 0x33fc474 0x3416700 0x34166dc 0x29d42e8 0x29d4154 0x29d3fb8 0x28835e0; do
    echo "--- $pc"
    $NDKBIN/llvm-addr2line -f -C -i -e "$SO" "$pc" | head -10
done
