#!/bin/bash
NDKBIN=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== abort message ==="
grep -aE "Abort message|libc\+\+abi|VclSpike|libreofficekit" /home/huang/vclspike-logcat.txt | tail -8
for pc in 0x294d74c 0x297ceb8 0x297d1c0; do
    echo -n "$pc -> "
    $NDKBIN/llvm-addr2line -f -C -e "$SO" "$pc" | paste -sd' | '
done
