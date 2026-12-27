#!/bin/bash
# Link the VCL demo shared library for Android against LO static libs + pixiewood GTK4.
# 用法: ARCH=arm64-v8a|x86_64 CORE=/home/huang/core bash link.sh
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
OUT=$OUTDIR/libvclspike.so
mkdir -p "$OUTDIR"
cd "$ROOT" || exit 1

export PKG_CONFIG_PATH=$G/lib/$ARCH/pkgconfig
export PKG_CONFIG_LIBDIR=$G/lib/$ARCH/pkgconfig
GTKLIBS=$(pkg-config --libs gtk4)
GTKCFLAGS=$(pkg-config --cflags gtk4)
[ -z "$GTKLIBS" ] && { echo "pkg-config gtk4 failed for $ARCH"; exit 1; }

# Writer/Calc/Impress 不静态链进 libvclspike.so，单独打成 libswlo.so/libsclo.so/libsdlo.so
# 由 cppuhelper 在首次查对应组件时 dlopen（见 link_modules.sh）
# LO 静态归档以 DISABLE_DYNLOADING 编译，SAL_DLLPUBLIC 是 hidden；拆成多个 .so 前
# 把归档成员的全局符号可见性提升为 default（只在 build 目录放补丁副本，不改源码树产物）。
PATCHDIR=$OUTDIR/patched-libs
python3 "$ROOT/promote_vis.py" "$PATCHDIR" $CORE/instdir/program/lib*.a

MODULE_ARCHIVES="libswlo.a libswdlo.a libsw_writerfilterlo.a libmswordlo.a libsclo.a libscdlo.a libscfiltlo.a libscuilo.a libsdlo.a libsddlo.a libsduilo.a libslideshowlo.a"
LOARCH=""
for a in $PATCHDIR/lib*.a; do
    [ -e "$a" ] || continue
    case "$(basename "$a")" in
        libswlo.a|libswdlo.a|libsw_writerfilterlo.a|libmswordlo.a|libsclo.a|libscdlo.a|libscfiltlo.a|libscuilo.a|libsdlo.a|libsddlo.a|libsduilo.a|libslideshowlo.a) continue ;;
    esac
    LOARCH="$LOARCH $a"
done
LIBARCH=$(ls $CORE/workdir/LinkTarget/Library/*.a 2>/dev/null | grep -v -E '/libslideshowlo\.a$')
EXTARCH=$(find $CORE/workdir/UnpackedTarball -name '*.a' 2>/dev/null | grep -v -E '/(host|build-side)/' | grep -v -E '/fontconfig/|/freetype/' )
STATICARCH=$(ls $CORE/workdir/LinkTarget/StaticLibrary/*.a 2>/dev/null | grep -v -E '/lib(swlo|swdlo|sw_writerfilterlo|mswordlo|sclo|scdlo|scfiltlo|scuilo|sdlo|sddlo|sduilo|slideshowlo)\.a$')

# 外部静态库（md4c/expat/boost/...）同样以 hidden 可见性编译；统一提升为 default 后再参与核心链接
STATIC_PATCHDIR=$OUTDIR/patched-static
if [ -n "$STATICARCH" ]; then
    python3 "$ROOT/promote_vis.py" "$STATIC_PATCHDIR" $STATICARCH
    STATICARCH="$STATIC_PATCHDIR/*.a"
fi

# ICU 归档编译时是 hidden 可见性；模块（Calc/Impress 的正则、双向文本等）需要从
# libvclspike.so 调用 ICU，所以把 ICU 的核心归档提升为 default 可见性后参与核心链接。
EXT_PATCHDIR=$OUTDIR/patched-ext
ICUARCH=""
NEWEXT=""
for a in $EXTARCH; do
    case "$a" in
        */icu/*/libicuuc.a|*/icu/*/libicui18n.a|*/icu/*/libicuio.a) ICUARCH="$ICUARCH $a" ;;
        *) NEWEXT="$NEWEXT $a" ;;
    esac
done
if [ -n "$ICUARCH" ]; then
    python3 "$ROOT/promote_vis.py" "$EXT_PATCHDIR" $ICUARCH
    NEWEXT="$NEWEXT $EXT_PATCHDIR/*.a"
fi
EXTARCH="$NEWEXT"
SRCS="demo.cxx component_maps.cxx shims.c"
[ -f stubs-$ARCH.c ] && SRCS="$SRCS stubs-$ARCH.c"
EXTRA_ROOTS=""
if [ -s "$OUTDIR/core-extra-roots.txt" ]; then
    EXTRA_ROOTS="@$OUTDIR/core-extra-roots.txt"
    echo "core-extra-roots: $(wc -l < "$OUTDIR/core-extra-roots.txt")"
fi

echo "arch: $ARCH ($TRIPLE)  LO archives: $(echo "$LOARCH" | wc -w)  libdir: $(echo "$LIBARCH" | wc -w)  external: $(echo "$EXTARCH" | wc -w)  static: $(echo "$STATICARCH" | wc -w)"

# fontconfig/freetype 一定要和 cairo 用同一份：LO 自带的静态库会和
# pixiewood 的 libfreetype.so/libfontconfig.so 形成两套实例，FcPattern/FT_Face
# 跨库传递会让 freetype 报错并传染给 cairo（surface 变 NO_MEMORY）。
$CXX --target=$TRIPLE -std=c++20 -fPIC -shared -O1 -g \
    -DANDROID -DDISABLE_DYNLOADING -DLIBO_INTERNAL_ONLY -DVCL_INTERNALS \
    -I$CORE/include -I$CORE/config_host -I$CORE/desktop/inc \
    -I$CORE/workdir/UnoApiHeadersTarget/udkapi/comprehensive \
    -I$CORE/workdir/UnoApiHeadersTarget/offapi/comprehensive \
    -I$CORE/workdir/CustomTarget/officecfg/registry \
    $GTKCFLAGS \
    -o $OUT $SRCS $EXTRA_ROOTS \
    -L$CORE/instdir/program \
    -Wl,--start-group $LOARCH $LIBARCH $EXTARCH $STATICARCH -Wl,--end-group \
    -L$G/lib/$ARCH $GTKLIBS -lfontconfig -lfreetype \
    -lGLESv2 -ljnigraphics -landroid -llog -lm -ldl -lz \
    -Wl,-Bsymbolic -Wl,-soname,libvclspike.so -Wl,--gc-sections \
    -static-libstdc++ 2>&1 | grep -E 'error|warning: .*demo\.cxx|demo\.cxx:[0-9]+' | head -40

echo "=== result ==="
ls -la $OUT 2>/dev/null || echo "LINK FAILED"
