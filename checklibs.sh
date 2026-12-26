#!/bin/bash
cd /home/huang/vclspike || exit 1
B=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
echo "=== FT defined inside so ==="
$B/llvm-nm -D --defined-only libvclspike.so | grep -c 'FT_'
echo "=== FT imported (undefined) ==="
$B/llvm-nm -D --undefined-only libvclspike.so | grep -c 'FT_'
echo "=== Fc defined / imported ==="
$B/llvm-nm -D --defined-only libvclspike.so | grep -c 'Fc'
$B/llvm-nm -D --undefined-only libvclspike.so | grep -c 'Fc'
echo "=== png/pixman defined ==="
$B/llvm-nm -D --defined-only libvclspike.so | grep -cE ' png_| pixman_'
echo "=== NEEDED (font related) ==="
$B/llvm-readelf -d libvclspike.so | grep -iE 'freetype|fontconfig|png|pixman'
