plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tiebafrosted.app"
    // flutter_local_notifications 23 需要 API 37；Flutter 默认仍是 36。
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications 需要 java.time 等 API 的 desugar 支持。
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tiebafrosted.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Release / Profile 走 Vulkan Impeller 避免 Skia 着色器编译卡顿与玻璃回退开销。
        manifestPlaceholders["enableImpeller"] = "true"
    }

    buildTypes {
        debug {
            // 仅 Debug 保留 Skia 以兼容部分旧 Vulkan 驱动模拟器。
            manifestPlaceholders["enableImpeller"] = "false"
        }
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
