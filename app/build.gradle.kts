plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.redhollow.vr"
    compileSdk = 35
    ndkVersion = "27.2.12479018"
    defaultConfig {
        applicationId = "com.redhollow.vr"
        minSdk = 29
        targetSdk = 35
        versionCode = 2
        versionName = "0.2"
        ndk { abiFilters += "arm64-v8a" }
    }
    // Shared test key: every build installs over the previous one. Not for store publication.
    signingConfigs.create("test") {
        storeFile = file("test.keystore"); storePassword = "android"; keyAlias = "test"; keyPassword = "android"
    }
    buildTypes {
        release { isMinifyEnabled = false; signingConfig = signingConfigs["test"] }
        debug { signingConfig = signingConfigs["test"] }
    }
    externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt"); version = "3.22.1" } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    lint { checkReleaseBuilds = false }
}
