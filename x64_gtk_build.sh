#!/bin/bash
# 为 x86_64 构建 GTK4 Android 运行库（pixiewood），保留已有 aarch64 产物。
exec > /home/huang/x64_gtk_build.log 2>&1
set -e
cd /home/huang/gtk
# 注意：pixiewood 用 Getopt::Long require_order，选项必须放在 manifest 位置参数之前
/home/huang/gtk-android-builder/pixiewood -C . prepare \
  -a /opt/android-studio \
  -s /home/huang/Android/sdk \
  -t /home/huang/android-ndk-r28c \
  --meson meson \
  /home/huang/pixiewood-manifest.xml
echo PREPARE_OK
ninja -C .pixiewood/bin-x86_64
echo NINJA_OK
ls -l /home/huang/gtk/.pixiewood/root/lib/x86_64/libgtk-4.so
