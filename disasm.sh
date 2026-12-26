#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== 反汇编 0x2d294d0 - 0x2d29500 ==="
$NDKBIN/llvm-objdump -d --start-address=0x2d294b0 --stop-address=0x2d29500 "$SO" | tail -30
echo
echo "=== 寄存器 ==="
grep -a "x0 \|x19 \|x20 \|x21 \|x29 \| sp \| lr " /home/huang/vclspike-logcat.txt | head -6
echo
echo "=== 附近几帧符号（无 -i） ==="
for pc in 0x2d294ec 0x2d7dd04 0x2889e3c 0x2889cfc 0x2870b3c; do
  echo -n "$pc -> "; $NDKBIN/llvm-addr2line -f -C -e "$SO" "$pc" | paste -sd' | '
done
