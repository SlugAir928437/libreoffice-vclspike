#!/bin/bash
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
$NM --defined-only /home/huang/core/instdir/program/libsvtlo.a | grep component_getFactory
$NM --defined-only /home/huang/core/instdir/program/libuno_cppuhelpergcc3.a | grep component_getFactory
echo "=== sfx ==="
$NM --defined-only /home/huang/core/instdir/program/libsfxlo.a | grep -i factory | head -5
echo "=== component files ==="
ls /home/huang/core/workdir/ComponentTarget/sfx2/util 2>/dev/null
