#!/bin/bash
# 用 pixiewood 构建 GTK4 的 Android 运行库（CI 与本地通用）。
#
# 需要的环境变量：
#   GTK_SRC        GTK 源码树（含 gdk/android 后端）
#   BUILDER        gtk-android-builder 源码树（pixiewood 脚本所在）
#   ARCH           目标架构：aarch64 / x86_64
#   ABI            目标 ABI：arm64-v8a / x86_64
#   ANDROID_HOME   Android SDK
#   ANDROID_NDK_HOME  Android NDK（r28c）
# 可选：
#   MANIFEST       pixiewood manifest，默认本目录的 pixiewood-manifest.xml
#   GTK_ROOT       安装树，默认 $GTK_SRC/.pixiewood/root
set -e
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
: "${GTK_SRC:?}" "${BUILDER:?}" "${ARCH:?}" "${ABI:?}"
: "${ANDROID_HOME:?}" "${ANDROID_NDK_HOME:?}"
MANIFEST=${MANIFEST:-$ROOT/pixiewood-manifest.xml}
GTK_ROOT=${GTK_ROOT:-$GTK_SRC/.pixiewood/root}

cd "$GTK_SRC"

# 注意：pixiewood 用 Getopt::Long 的 require_order，选项必须写在 manifest 之前
"$BUILDER/pixiewood" -C . prepare \
    -a "$ANDROID_HOME" \
    -s "$ANDROID_HOME" \
    -t "$ANDROID_NDK_HOME" \
    --meson meson \
    "$MANIFEST"

ninja -C ".pixiewood/bin-$ARCH"

# 全量安装：LO 的 configure 需要 pkg-config 与头文件，APK 需要 lib/*.so 与 share/*
meson install -C ".pixiewood/bin-$ARCH" --destdir "$GTK_ROOT"

# pixiewood 的 .pc 里 prefix=/，改成安装树根，否则 -I/-L 会指向 /include、/lib
for f in "$GTK_ROOT"/lib/"$ABI"/pkgconfig/*.pc; do
    sed -i "s|^prefix=.*|prefix=$GTK_ROOT/|" "$f"
done

ls -l "$GTK_ROOT/lib/$ABI/libgtk-4.so"
sed -n '1,3p' "$GTK_ROOT/lib/$ABI/pkgconfig/gtk4.pc"
