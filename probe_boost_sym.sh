#!/bin/bash
cd /home/huang/core || exit 1
NM=/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-nm
SYM='_ZN5boost6locale6detail8facet_idINS0_4infoEE2idE'
echo "=== referenced (U) in LO archives ==="
for a in instdir/program/lib*.a; do
    out=$($NM -A "$a" 2>/dev/null | grep "$SYM" | head -3)
    [ -n "$out" ] && echo "$a: $out"
done
echo "=== referenced in external archives ==="
for a in $(find workdir/UnpackedTarball -name '*.a' 2>/dev/null); do
    out=$($NM -A "$a" 2>/dev/null | grep "$SYM" | head -2)
    [ -n "$out" ] && echo "$a: $out"
done
echo "=== boost locale sources present? ==="
ls workdir/UnpackedTarball/boost/libs/locale/src/ 2>/dev/null | head -5
