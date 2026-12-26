#!/bin/bash
# 统计各静态库里 component_getFactory 符号
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
cd /home/huang/core/instdir/program || exit 1
for f in lib*.a; do
    n=$($NM --defined-only "$f" 2>/dev/null | grep -c component_getFactory)
    if [ "$n" != "0" ]; then
        echo "$f $n"
    fi
done
