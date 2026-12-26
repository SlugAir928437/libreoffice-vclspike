#!/bin/bash
set -e
cd /home/huang/vclspike/android
export ANDROID_HOME=/home/huang/Android/sdk
export ANDROID_SDK_ROOT=/home/huang/Android/sdk
export ANDROID_NDK_HOME=/home/huang/android-ndk-r28c
./gradlew --no-daemon :app:assembleDebug "$@"
ls -la app/build/outputs/apk/debug/
