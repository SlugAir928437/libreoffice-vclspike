#!/bin/bash
B=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin
SO=/home/huang/vclspike/libvclspike.so
echo "=== FT_ symbols defined inside our so (would be stubs) ==="
$B/llvm-nm -D --defined-only "$SO" | grep -c ' T FT_'
echo "=== FT_ symbols imported ==="
$B/llvm-nm -D --undefined-only "$SO" | grep -c 'FT_'
echo "=== FT_New_Face / FT_Init_FreeType binding ==="
$B/llvm-nm -D "$SO" | grep -E 'FT_New_Face|FT_Init_FreeType' | head -5
echo "=== Fc symbols defined / imported ==="
$B/llvm-nm -D --defined-only "$SO" | grep -c ' T Fc'
$B/llvm-nm -D --undefined-only "$SO" | grep -c 'Fc'
echo "=== NEEDED freetype/fontconfig ==="
$B/llvm-readelf -d "$SO" | grep -iE 'freetype|fontconfig'
