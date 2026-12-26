#!/bin/bash
# 组装 VCL demo 的 APK：同步 LO 运行时配置到 assets、生成符号桩、重链接、打 APK
# 用法: ARCH=arm64-v8a|x86_64 bash assemble.sh
set -e
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ARCH=${ARCH:-arm64-v8a}
case "$ARCH" in
    arm64-v8a) CORE=${CORE:-/home/huang/core} ;;
    x86_64)    CORE=${CORE:-/home/huang/core-x64} ;;
    *) echo "unsupported ARCH=$ARCH"; exit 1 ;;
esac
export ARCH CORE
export G=${G:-/home/huang/gtk/.pixiewood/root}
export NDK=${NDK:-/home/huang/android-ndk-r28c}
export LO_PROG=$CORE/instdir/program
PROJ=$ROOT/android
ASSETS=$PROJ/app/src/main/assets
JNI=$PROJ/app/src/main/jniLibs/$ARCH
cd "$ROOT"

echo "=== assemble $ARCH (core: $CORE) ==="
mkdir -p "$ASSETS/share/registry/res" "$JNI"
cp "$CORE/workdir/XcdTarget/main.xcd" "$ASSETS/share/registry/main.xcd"
# --with-lang 为空时没有 langpack xcd，InstalledLocales 集合是空的，
# desktop 的 langselect 会因找不到可用 UI 语言而中止；这里补上 en-US
python3 "$PWD/inject_locales.py" "$ASSETS/share/registry/main.xcd" en-US

# VCL 的 .ui 对话框/StartCenter 布局：按安装布局铺到 assets
bash "$PWD/gen_uiconfig.sh"
# AAssetDir 不枚举子目录，运行时按清单逐条解压
(cd "$ASSETS" && find share/config -type f | sort) > "$ASSETS/share/config.list"
echo "config.list: $(wc -l < "$ASSETS/share/config.list") 条"

cp "$CORE/workdir/XcdTarget/registry_en-US.xcd" "$ASSETS/share/registry/res/registry_en-US.xcd"

# UNO 运行时数据：types.rdb 必须同时含 udkapi 与 offapi 的实体，
# 只合并 rdb 会让 offapi 类型在运行期解析不到（依赖的 udkapi 类型缺失），
# 这里把两棵 idl 树用符号链接拼起来再一次性生成。
TYPES=$ROOT/types.rdb
if [ ! -f "$TYPES" ] || [ "$CORE/udkapi/com" -nt "$TYPES" ] || [ "$CORE/offapi/com" -nt "$TYPES" ]; then
    ROOT=/tmp/vclspike-unoall
    rm -rf "$ROOT"
    mkdir -p "$ROOT"
    cp -rs "$CORE/udkapi/com" "$ROOT/com"
    cp -rs --update=none "$CORE/offapi/com/." "$ROOT/com/"
    "$CORE/instdir_for_build/sdk/bin/unoidl-write" "$ROOT" "$TYPES"
fi
cp "$TYPES" "$ASSETS/share/registry/types.rdb"
# services.rdb = ure 基础服务 + 已链接进来的各模块组件
python3 "$ROOT/merge_rdb.py" \
    "$CORE/workdir/Rdb/ure/services.rdb" "$ASSETS/share/registry/services.rdb" \
    $(find "$CORE/workdir/ComponentTarget" -name '*.component' | sort)
# 依据 rdb 生成静态组件表（component_maps.cxx）
VCLSPIKE_DIR="$ROOT" python3 "$ROOT/gen_maps.py" "$ASSETS/share/registry/services.rdb"
ls -l "$ASSETS/share/registry"

# 先不带桩链接一次，找出设备上无法解析的符号，再生成桩重链接
rm -f "stubs-$ARCH.c"
bash link.sh >/dev/null 2>&1 || true
bash find_missing_syms.sh | head -1
bash gen_stubs.sh
bash link.sh
cp "build-$ARCH/libvclspike.so" "$JNI/"
VCLSPIKE_ABI=$ARCH GTK_ANDROID_ROOT=$G bash build_apk.sh > "$ROOT/gradle-$ARCH.log" 2>&1
tail -2 "$ROOT/gradle-$ARCH.log"
