#!/bin/bash
AR=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-ar
echo "=== bootstrap members ==="
$AR t /home/huang/core/instdir/program/libbootstraplo.a
echo "=== grep component_getFactory definition rule ==="
grep -rn "component_getFactory" /home/huang/core/solenv/gbuild/*.mk | head -10
