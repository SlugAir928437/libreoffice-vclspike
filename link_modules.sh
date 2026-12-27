#!/bin/bash
# 把 Writer/Calc/Impress 从 libvclspike.so 拆出来，各自链接成独立共享库：
#   libswlo.so  <- libswlo.a libswdlo.a libsw_writerfilterlo.a libmswordlo.a
#   libsclo.so  <- libsclo.a libscdlo.a libscfiltlo.a libscuilo.a
#   libsdlo.so  <- libsdlo.a libsddlo.a libsduilo.a libslideshowlo.a
# 公共 LO 代码（VCL/sfx/fwk/svx/xmloff/oox/...）仍在 libvclspike.so 里，
# 模块库通过 DT_NEEDED libvclspike.so 解析公共符号；组件由 cppuhelper dlopen。
# 用法: ARCH=arm64-v8a CORE=/home/huang/core G=... bash link_modules.sh
set -o pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ARCH=${ARCH:-arm64-v8a}
case "$ARCH" in
    arm64-v8a) TRIPLE=aarch64-linux-android30 ;;
    x86_64)    TRIPLE=x86_64-linux-android30 ;;
    *) echo "unsupported ARCH=$ARCH"; exit 1 ;;
esac
CORE=${CORE:-/home/huang/core}
G=${G:-/home/huang/gtk/.pixiewood/root}
NDK=${NDK:-/home/huang/android-ndk-r28c}
CXX=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/clang++
OUTDIR=$ROOT/build-$ARCH
PROG=$CORE/instdir/program
PATCHDIR=$OUTDIR/patched-libs
cd "$ROOT" || exit 1

if [ ! -f "$OUTDIR/libvclspike.so" ]; then
    echo "missing $OUTDIR/libvclspike.so; run link.sh first" >&2
    exit 1
fi

# 模块归档已按 Android 下 SAL_DLLPUBLIC=default 可见性的原样编译，直接使用原始归档：
# 只导出真正带 SAL_DLLPUBLIC 的接口和组件入口，不把模块内部 hidden 符号全部暴露出去。
# 公共 LO 归档则来自 core/instdir/program（未重编的库由 promote_vis.py 在 patched-libs 中提升可见性）。
mkdir -p "$OUTDIR"

MODULE_ARCHIVES_RE='libswlo\.a|libswdlo\.a|libsw_writerfilterlo\.a|libmswordlo\.a|libsclo\.a|libscdlo\.a|libscfiltlo\.a|libscuilo\.a|libsdlo\.a|libsddlo\.a|libsduilo\.a|libslideshowlo\.a'
STATICARCH=$(ls $CORE/workdir/LinkTarget/StaticLibrary/*.a 2>/dev/null | grep -v -E "/($MODULE_ARCHIVES_RE)$")
EXTARCH=$(find $CORE/workdir/UnpackedTarball -name '*.a' 2>/dev/null | grep -v -E '/(host|build-side)/' | grep -v -E '/fontconfig/|/freetype/' )

# 从 gen_maps.py 生成的清单里取每个模块的组件构造器入口，用 -u 保留
module_roots() {
    local dso=$1
    [ -f module_symbols.txt ] || return 0
    awk -v d="$dso" '$1 == d { printf "-Wl,-u,%s ", $2 }' module_symbols.txt
}

link_one() {
    local dso=$1
    shift
    local archs="$*"
    local roots
    roots=$(module_roots "$dso")
    local log=$OUTDIR/link-$dso.log
    echo "=== $dso ==="
    # 不能加 -Bsymbolic：否则 RTTI/typeinfo 等 weak 符号会被绑定到各模块自己的副本，
    # 跨 DSO 的 C++ 异常（如 sd 抛出 UnknownPropertyException 由 sfx 捕获）无法匹配而 terminate。
    $CXX --target=$TRIPLE -shared -O1 -g -nostdlib++ \
        -Wl,-soname,$dso -Wl,--allow-shlib-undefined -Wl,--gc-sections \
        $roots \
        -o "$OUTDIR/$dso" \
        -Wl,--start-group $archs -Wl,--end-group \
        -L"$OUTDIR" -l:libvclspike.so \
        -L"$G/lib/$ARCH" -lGLESv2 -ljnigraphics -landroid -llog -lm -ldl -lz \
        > "$log" 2>&1
    local rc=$?
    if [ $rc -ne 0 ]; then
        echo "LINK FAILED: $dso"
        tail -30 "$log"
        return $rc
    fi
    tail -3 "$log"
    ls -la "$OUTDIR/$dso"
    return 0
}

link_one libswlo.so \
    $PROG/libswlo.a $PROG/libswdlo.a $PROG/libsw_writerfilterlo.a $PROG/libmswordlo.a
link_one libsclo.so \
    $PROG/libsclo.a $PROG/libscdlo.a $PROG/libscfiltlo.a $PROG/libscuilo.a
link_one libsdlo.so \
    $PROG/libsdlo.a $PROG/libsddlo.a $PROG/libsduilo.a $PROG/libslideshowlo.a

echo "=== module libs result ==="
ls -la "$OUTDIR"/libswlo.so "$OUTDIR"/libsclo.so "$OUTDIR"/libsdlo.so 2>/dev/null || echo "SOME MODULE LIBS FAILED"