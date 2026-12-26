#!/bin/bash
cd /home/huang/vclspike
LLVM=$HOME/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-addr2line
for pc in 0x647f1ec 0x647d5a4 0x6478330 0x551e1a0 0x551e61c 0x5522048 0x548c6e8 0x54cc938 0x54ceaf8 0x56118a4 0x60cf7e0 0x60cd864 0x643ffd0 0x643f53c 0x643eb90 0x62d4e6c 0x62d4dac 0x567f138 0x453c2b0; do
  echo -n "$pc "
  $LLVM -f -C -e libvclspike.so "$pc" | tr '\n' ' '
  echo
done
