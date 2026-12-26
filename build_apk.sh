#!/bin/bash
# 打 APK：ABI 由 VCLSPIKE_ABI 决定，SDK/NDK 可用环境变量覆盖（CI 里由 workflow 设置）
set -e
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$ROOT/android"
export ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/home/huang/Android/sdk}}
export ANDROID_SDK_ROOT=${ANDROID_SDK_ROOT:-$ANDROID_HOME}
export ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-${NDK:-/home/huang/android-ndk-r28c}}
# Gradle 有时不把更新后的 jniLibs/*.so 重新合并进 APK（会留下旧 so），
# 打 debug APK 前清掉原生库合并缓存与旧包，确保每次打包用的是刚链接的库。
rm -rf app/build/intermediates/merged_native_libs \
       app/build/intermediates/stripped_native_libs \
       app/build/outputs/apk/debug/app-debug.apk
./gradlew --no-daemon :app:assembleDebug "$@"
ls -la app/build/outputs/apk/debug/
