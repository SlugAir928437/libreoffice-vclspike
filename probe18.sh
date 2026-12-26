#!/bin/bash
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
cd /home/huang/core/instdir/program || exit 1
for sym in SvXMLExport ExportMeta_ ; do
    echo "=== $sym ==="
    for f in lib*.a; do
        if $NM --defined-only "$f" 2>/dev/null | grep -q "$sym"; then
            echo "  $f"
        fi
    done
done
