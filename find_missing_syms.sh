#!/bin/bash
# 计算 libvclspike.so 中在设备上无法解析的未定义符号（排除 pixiewood GTK 库与 NDK 系统库提供的符号）
# 用法: ARCH=arm64-v8a|x86_64 bash find_missing_syms.sh
ARCH=${ARCH:-arm64-v8a}
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
G=${G:-/home/huang/gtk/.pixiewood/root}
NDKBIN=${NDKBIN:-/home/huang/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin}
case "$ARCH" in
    arm64-v8a) SYSARCH=aarch64-linux-android ;;
    x86_64)    SYSARCH=x86_64-linux-android ;;
    *) echo "unsupported ARCH=$ARCH"; exit 1 ;;
esac
READELF=$NDKBIN/llvm-readelf
SO=$ROOT/build-$ARCH/libvclspike.so
GTKLIB=$G/lib/$ARCH
SYSROOT=$NDKBIN/../sysroot/usr/lib/$SYSARCH/30
OUT=/tmp/missing-$ARCH.txt

$READELF --dyn-syms -W "$SO" | awk '$7=="UND" && $8!="" {print $8}' | sed 's/@.*//' | sort -u > /tmp/u-$ARCH.txt
for f in $GTKLIB/*.so*; do
    $READELF --dyn-syms -W "$f" 2>/dev/null | awk '$7!="UND" && $8!="" {print $8}' | sed 's/@.*//'
done | sort -u > /tmp/prov_gtk-$ARCH.txt
for f in $SYSROOT/libc.so $SYSROOT/libm.so $SYSROOT/libdl.so $SYSROOT/liblog.so $SYSROOT/libandroid.so $SYSROOT/libz.so $SYSROOT/libGLESv2.so $SYSROOT/libjnigraphics.so; do
    [ -f "$f" ] || continue
    $READELF --dyn-syms -W "$f" 2>/dev/null | awk '$7!="UND" && $8!="" {print $8}' | sed 's/@.*//'
done | sort -u > /tmp/prov_sys-$ARCH.txt
cat /tmp/prov_gtk-$ARCH.txt /tmp/prov_sys-$ARCH.txt | sort -u > /tmp/prov-$ARCH.txt

comm -23 /tmp/u-$ARCH.txt /tmp/prov-$ARCH.txt > "$OUT"
echo "[$ARCH] undefined: $(wc -l < /tmp/u-$ARCH.txt)  provided: $(wc -l < /tmp/prov-$ARCH.txt)  missing: $(wc -l < "$OUT")"
echo "=== missing symbols ==="
cat "$OUT" | head -60
echo "=== missing count by prefix ==="
awk '{ if (match($0,/^[A-Za-z_]+/)) print substr($0,1,RLENGTH) }' "$OUT" | sort | uniq -c | sort -rn | head -20
