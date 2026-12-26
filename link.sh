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

LOARCH=$(ls $CORE/instdir/program/lib*.a 2>/dev/null)
LIBARCH=$(ls $CORE/workdir/LinkTarget/Library/*.a 2>/dev/null)
EXTARCH=$(find $CORE/workdir/UnpackedTarball -name '*.a' 2>/dev/null | grep -v -E '/(host|build-side)/' | grep -v -E '/fontconfig/|/freetype/' )
STATICARCH=$(ls $CORE/workdir/LinkTarget/StaticLibrary/*.a 2>/dev/null)
SRCS="demo.cxx component_maps.cxx"
[ -f stubs-$ARCH.c ] && SRCS="$SRCS stubs-$ARCH.c"

echo "arch: $ARCH ($TRIPLE)  LO archives: $(echo "$LOARCH" | wc -w)  libdir: $(echo "$LIBARCH" | wc -w)  external: $(echo "$EXTARCH" | wc -w)  static: $(echo "$STATICARCH" | wc -w)"

# fontconfig/freetype 一定要和 cairo 用同一份：LO 自带的静态库会和
# pixiewood 的 libfreetype.so/libfontconfig.so 形成两套实例，FcPattern/FT_Face
# 跨库传递会让 freetype 报错并传染给 cairo（surface 变 NO_MEMORY）。
$CXX --target=$TRIPLE -std=c++20 -fPIC -shared -O1 -g \
    -DANDROID -DDISABLE_DYNLOADING -DLIBO_INTERNAL_ONLY -DVCL_INTERNALS \
    -I$CORE/include -I$CORE/config_host -I$CORE/desktop/inc \
    -I$CORE/workdir/UnoApiHeadersTarget/udkapi/comprehensive \
    -I$CORE/workdir/UnoApiHeadersTarget/offapi/comprehensive \
    $GTKCFLAGS \
    -o $OUT $SRCS \
    -L$CORE/instdir/program \
    -Wl,--start-group $LOARCH $LIBARCH $EXTARCH $STATICARCH -Wl,--end-group \
    -L$G/lib/$ARCH $GTKLIBS -lfontconfig -lfreetype \
    -lGLESv2 -ljnigraphics -landroid -llog -lm -ldl -lz \
    -Wl,--version-script=vclspike.map -Wl,--gc-sections \
    -static-libstdc++ 2>&1 | tail -40

echo "=== result ==="
ls -la $OUT 2>/dev/null || echo "LINK FAILED"
