#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== 崩溃块全部帧 ==="
awk '/Abort message|Cause: null/{f=1} f' /home/huang/vclspike-logcat.txt | grep -aE "#[0-9]+ pc" | head -40
echo
echo "=== 符号化 0x2d294ec ==="
$NDKBIN/llvm-addr2line -f -C -i -e "$SO" 0x2d294ec | head -20
echo
echo "=== VclSpike 前后 40 行上下文 ==="
grep -an "InitVCL() ok" /home/huang/vclspike-logcat.txt | head -3
