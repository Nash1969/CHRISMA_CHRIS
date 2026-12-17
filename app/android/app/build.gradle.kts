// Production signing stays owner-controlled. The separately opted-in compatibility
// builds use release optimizations with the existing testers' debug certificate.
// Never fall back to debug signing when production signing is requested.
val releaseKeystore: String? = System.getenv("CHRISMA_KEYSTORE")
val releasePassword: String? = System.getenv("CHRISMA_KEYSTORE_PASSWORD")
val releaseAlias: String = System.getenv("CHRISMA_KEY_ALIAS") ?: "chrisma"

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.chrismachris.chrisma_chris"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.chrismachris.game"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // Android 8.0
        targetSdk = flutter.targetSdkVersion
        // All direct-download variants share the pubspec code (see gradle.properties).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeystore != null && releasePassword != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = releasePassword
                keyAlias = releaseAlias
                keyPassword = releasePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (System.getenv("CHRISMA_TEST_UPDATE") == "1") {
                check(releaseKeystore == null && releasePassword == null) {
                    "Cannot combine test updates with production signing."
                }
                signingConfigs.getByName("debug")
            } else {
                signingConfigs.findByName("release")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
