#!/bin/bash
# 打 APK：ABI 由 VCLSPIKE_ABI 决定，SDK/NDK 可用环境变量覆盖（CI 里由 workflow 设置）
set -e
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$ROOT/android"
export ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/home/huang/Android/sdk}}
export ANDROID_SDK_ROOT=${ANDROID_SDK_ROOT:-$ANDROID_HOME}
export ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-${NDK:-/home/huang/android-ndk-r28c}}
./gradlew --no-daemon :app:assembleDebug "$@"
ls -la app/build/outputs/apk/debug/
