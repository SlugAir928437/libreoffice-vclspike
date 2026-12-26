#!/bin/bash
cd /home/huang/core || exit 1
echo '=== uno_getMapping def ==='
grep -rn 'uno_getMappingByEnvironment\|uno_getMapping(' --include=*.cxx . | head -8
echo '=== mapping provider init ==='
grep -rn 'MappingProvider\|uno_setMapping' --include=*.cxx cppu/ | head -10
echo '=== syms in libuno_cppu ==='
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
$NM --defined-only instdir/program/libuno_cppu.a | grep -i 'mapping' | head -10
echo '=== stub file entries (first 20) ==='
head -30 /home/huang/vclspike/stubs.c 2>/dev/null
