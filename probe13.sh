#!/bin/bash
cd /home/huang/core || exit 1
echo '=== source definitions ==='
grep -rn 'uno_initEnvironment\|uno_ext_getMapping' --include=*.cxx --include=*.c . | grep -v 'extern' | head -10
echo '=== which lib defines them (search all .a) ==='
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
for f in instdir/program/lib*.a; do
    out=$($NM --defined-only "$f" 2>/dev/null | grep -w -E 'uno_initEnvironment|uno_ext_getMapping')
    if [ -n "$out" ]; then
        echo "--- $f"
        echo "$out" | head -4
    fi
done
