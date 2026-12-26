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
# 配置是按模块拆分的：main.xcd 只含 base/chart 过滤器，Writer/Calc/Impress 的
# 过滤器、类型检测和导入导出配置分别在 writer.xcd / calc.xcd / impress.xcd /
# graphicfilter.xcd 等文件里，必须全部随 APK 打包，否则 FilterFactory 只剩 3 个
# 过滤器，打开 pptx 会弹出只有 Chart/Help 选项的 Filter Selection 对话框。
for x in base calc writer cjk ctl ctlseqcheck draw graphicfilter impress lingucomponent main math xsltfilter; do
    cp "$CORE/workdir/XcdTarget/$x.xcd" "$ASSETS/share/registry/$x.xcd"
done
for x in pdfimport ogltrans; do
    if [ -f "$CORE/workdir/XcdTarget/$x.xcd" ]; then
        cp "$CORE/workdir/XcdTarget/$x.xcd" "$ASSETS/share/registry/$x.xcd"
    fi
done
# VCL 的 .ui 对话框/StartCenter 布局：按安装布局铺到 assets
bash "$PWD/gen_uiconfig.sh"
# 图标主题、品牌图与模块配置（writer.xcd 等），并生成 share/config.list 与 program/shell.list
CORE="$CORE" ASSETS="$ASSETS" bash "$PWD/sync_ui_assets.sh"

# 多语言：构建 .mo + 本地化 xcd，注入 InstalledLocales 并生成解压清单
CORE="$CORE" bash "$PWD/sync_i18n_assets.sh"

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

# 先不带桩链接核心库，找出设备上无法解析的符号，再生成桩重链接
rm -f "stubs-$ARCH.c" "build-$ARCH/core-extra-roots.txt" "build-$ARCH/unresolved-core-roots.txt" \
      "build-$ARCH/missing-$ARCH.txt" "build-$ARCH/libswlo.so" "build-$ARCH/libsclo.so" "build-$ARCH/libsdlo.so"
bash link.sh >/dev/null 2>&1 || true
bash find_missing_syms.sh | head -1
bash gen_stubs.sh
bash link.sh
# 把 Writer/Calc/Impress 拆成独立动态库 libswlo.so/libsclo.so/libsdlo.so
bash link_modules.sh
# 模块库依赖的公共符号可能因核心库 --gc-sections 被裁掉；由 gen_core_roots.py 生成 -u
# 根符号并反复重链，直到所有 .so 的未定义符号都能由核心库/系统库/桩解析
for pass in 1 2 3 4; do
    bash find_missing_syms.sh | head -1
    if [ ! -s "build-$ARCH/missing-$ARCH.txt" ]; then
        break
    fi
    python3 "$ROOT/gen_core_roots.py"
    bash gen_stubs.sh
    bash link.sh
    bash link_modules.sh
done
bash find_missing_syms.sh | head -1
if [ -s "build-$ARCH/missing-$ARCH.txt" ]; then
    echo "ERROR: 仍有无法解析的符号：" >&2
    head -20 "build-$ARCH/missing-$ARCH.txt" >&2
    exit 1
fi
# 拆分出的模块 .so 里的弱 RTTI 定义改为引用核心库的唯一副本，保证跨 DSO catch 正常
python3 "$ROOT/unify_module_typeinfo.py" \
    "build-$ARCH/libvclspike.so" "build-$ARCH/libswlo.so" "build-$ARCH/libsclo.so" "build-$ARCH/libsdlo.so"
cp "build-$ARCH/libvclspike.so" "build-$ARCH/libswlo.so" "build-$ARCH/libsclo.so" "build-$ARCH/libsdlo.so" "$JNI/"
VCLSPIKE_ABI=$ARCH GTK_ANDROID_ROOT=$G bash build_apk.sh > "$ROOT/gradle-$ARCH.log" 2>&1
tail -2 "$ROOT/gradle-$ARCH.log"
