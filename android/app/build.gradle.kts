plugins {
    id("com.android.application")
}

val gtkRoot = System.getenv("GTK_ANDROID_ROOT") ?: "/home/huang/gtk/.pixiewood/root"
val ndkDir = System.getenv("ANDROID_NDK_HOME") ?: "/home/huang/android-ndk-r28c"
// 目标 ABI 由 VCLSPIKE_ABI 决定（arm64-v8a / x86_64），默认与以前一致
val targetAbi = System.getenv("VCLSPIKE_ABI") ?: "arm64-v8a"

android {
    namespace = "org.gtk.vclspike"
    compileSdk = 36
    ndkPath = ndkDir

    defaultConfig {
        applicationId = "org.gtk.vclspike"
        minSdk = 30
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        ndk {
            abiFilters += targetAbi
        }
    }

    // libvclspike.so 是预编译好的（vclspike/link.sh），GTK4 及其依赖来自 pixiewood 安装树。
    sourceSets.getByName("main") {
        jniLibs.srcDirs("$gtkRoot/lib", "src/main/jniLibs")
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        getByName("debug") {
            isJniDebuggable = true
        }
    }
}
