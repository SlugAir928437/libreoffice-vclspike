#!/bin/bash
# 复制 spike 工程为 VCL demo 工程（去掉 CMake/externalNativeBuild，用预编译好的 libvclspike.so）
set -e
SRC=/home/huang/gtk4-android-spike
DST=/home/huang/vclspike/android

rm -rf "$DST"
mkdir -p "$DST/app/src/main/jniLibs/arm64-v8a"
mkdir -p "$DST/app/src/main/java" "$DST/app/src/main/assets"

cp "$SRC/gradlew" "$SRC/gradlew.bat" "$SRC/settings.gradle.kts" "$SRC/gradle.properties" "$DST/"
cp -r "$SRC/gradle" "$DST/gradle"
cp "$SRC/build.gradle" "$DST/build.gradle" 2>/dev/null || true

# Java glue + assets（字体/GTK 运行时资源）
cp -r "$SRC/app/src/main/java/." "$DST/app/src/main/java/"
cp -r "$SRC/app/src/main/assets/." "$DST/app/src/main/assets/"

# 我们的 VCL demo .so
cp /home/huang/vclspike/libvclspike.so "$DST/app/src/main/jniLibs/arm64-v8a/"

ls -la "$DST"
echo OK
