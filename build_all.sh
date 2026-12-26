#!/bin/bash
# 一键出包：GTK4(Android) → LibreOffice 静态库 → libvclspike.so → APK
#
# 用法：
#   bash build_all.sh                 # 默认 arm64-v8a
#   bash build_all.sh x86_64          # x86_64（默认用 ~/core-x64 源码树）
#   bash build_all.sh x86_64 --dry-run         # 只打印将要执行的步骤
#   bash build_all.sh --force-gtk              # 重编 GTK4
#   bash build_all.sh --force-configure        # 重跑 configure
#
# 可覆盖的环境变量：
#   CORE              LO 源码树（默认 arm64: ~/core，x86_64: ~/core-x64）
#   GTK_SRC / BUILDER GTK 源码树 / gtk-android-builder（默认 ~/gtk、~/gtk-android-builder）
#   G                 GTK4 安装树（默认 $GTK_SRC/.pixiewood/root）
#   ANDROID_HOME / ANDROID_NDK_HOME / JAVA_HOME
#   API_LEVEL（默认 30）  JOBS（默认 nproc）
#
# 说明：各步骤都是增量的——GTK 产物已存在就跳过，config_host.mk 的 host 匹配就跳过
# autogen，LO 的 make 只编变更部分；assemble 每次都重新生成 assets 并打 APK。
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

ABI=arm64-v8a
DRY=0
FORCE_GTK=0
FORCE_CONFIGURE=0
for arg in "$@"; do
    case "$arg" in
        arm64-v8a|x86_64) ABI=$arg ;;
        --dry-run|-n) DRY=1 ;;
        --force-gtk) FORCE_GTK=1 ;;
        --force-configure) FORCE_CONFIGURE=1 ;;
        -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
        *) echo "未知参数: $arg（--help 看用法）" >&2; exit 1 ;;
    esac
done

case "$ABI" in
    arm64-v8a) ARCH=aarch64; HOST=aarch64-linux-android; DEFAULT_CORE=$HOME/core ;;
    x86_64)    ARCH=x86_64;  HOST=x86_64-linux-android;  DEFAULT_CORE=$HOME/core-x64 ;;
esac

CORE=${CORE:-$DEFAULT_CORE}
GTK_SRC=${GTK_SRC:-$HOME/gtk}
BUILDER=${BUILDER:-$HOME/gtk-android-builder}
G=${G:-$GTK_SRC/.pixiewood/root}
ANDROID_HOME=${ANDROID_HOME:-$HOME/Android/sdk}
ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-${NDK:-$HOME/android-ndk-r28c}}
NDK=$ANDROID_NDK_HOME
JAVA_HOME=${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}
API_LEVEL=${API_LEVEL:-30}
JOBS=${JOBS:-$(nproc)}

export CORE G NDK ANDROID_HOME ANDROID_NDK_HOME JAVA_HOME API_LEVEL
export ABI VCLSPIKE_ABI=$ABI GTK_ANDROID_ROOT=$G ARCH HOST

step() { echo; echo "===== $* ====="; }
run()  { if [ "$DRY" = 1 ]; then echo "[dry-run] $*"; else "$@"; fi; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "缺少命令: $1" >&2; exit 1; }; }

START=$SECONDS
step "目标"
cat <<EOF
  ABI            $ABI ($ARCH / $HOST)
  LO 源码        $CORE
  GTK 源码       $GTK_SRC
  GTK 安装树     $G
  NDK            $NDK
  SDK            $ANDROID_HOME
  JDK            $JAVA_HOME
  并行度         $JOBS
EOF

need clang++
need ninja
need python3
need java
if ! command -v meson >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/meson" ]; then
    echo "缺少 meson（pip3 install --user 'meson>=1.6'）" >&2
    exit 1
fi

# 0. x86_64 需要自己的源码树（workdir/instdir 不能和 arm64 共用）
if [ ! -d "$CORE" ]; then
    if [ "$ABI" = x86_64 ]; then
        step "创建 x86_64 源码树（硬链接复制）"
        run env CORE_SRC=${CORE_SRC:-$HOME/core} CORE_X64=$CORE bash "$ROOT/setup_core_x64.sh"
    else
        echo "找不到 LO 源码树: $CORE" >&2
        exit 1
    fi
fi

# 1. GTK4（pixiewood）：产物已存在就跳过
if [ "$FORCE_GTK" = 0 ] && [ -f "$G/lib/$ABI/libgtk-4.so" ]; then
    step "GTK4 ($ABI) 已存在，跳过"
else
    step "构建 GTK4 ($ABI)"
    run env GTK_SRC=$GTK_SRC BUILDER=$BUILDER GTK_ROOT=$G ARCH=$ARCH ABI=$ABI \
        bash "$ROOT/ci/build-gtk4.sh"
fi

# 2. LO 静态库：config_host.mk 的 host 匹配就跳过 configure
SKIP_CONFIGURE=0
if [ "$FORCE_CONFIGURE" = 0 ] && [ -f "$CORE/config_host.mk" ] \
   && grep -q "^export HOST_PLATFORM=$ARCH-unknown-linux-android" "$CORE/config_host.mk"; then
    SKIP_CONFIGURE=1
fi
step "构建 LO 静态库（SKIP_CONFIGURE=$SKIP_CONFIGURE）"
# 本机没装 ccache 时不要加 --enable-ccache，否则 configure 直接报错
CCACHE=0
command -v ccache >/dev/null 2>&1 && CCACHE=1
run env SKIP_CONFIGURE=$SKIP_CONFIGURE ENABLE_CCACHE=$CCACHE PARALLELISM=$JOBS \
    bash "$ROOT/ci/build-lo-libs.sh"

# 3. 组装 + 链接 + 打 APK
step "组装 libvclspike.so 并打 APK"
run env ARCH=$ABI CORE=$CORE G=$G NDK=$NDK bash "$ROOT/assemble.sh"

APK=$ROOT/android/app/build/outputs/apk/debug/app-debug.apk
# 两个 ABI 的产物路径相同，留一份带 ABI 的副本，避免互相覆盖后分不清
if [ "$DRY" = 0 ]; then
    cp "$APK" "${APK%.apk}-$ABI.apk"
fi

step "完成（$((SECONDS - START)) 秒）"
if [ "$DRY" = 1 ]; then
    echo "预计产物: $APK"
else
    ls -l "$APK" "${APK%.apk}-$ABI.apk"
    echo "安装: adb install -r \"${APK%.apk}-$ABI.apk\""
fi
