plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val trialKeystore: String? = System.getenv("ELITE_TRIAL_KEYSTORE_PATH")
val trialPassword: String? = System.getenv("ELITE_TRIAL_KEYSTORE_PASSWORD")

android {
    namespace = "com.valor.invite_generator"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.valor.invite_generator.trial"
        // 23+: Android Keystore AES-GCM (owner-key storage).
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Stable ELITE TRIAL signing (CI secret, same key as DeliveryFlow
    // trial): new builds install OVER previous trial builds.
    if (!trialKeystore.isNullOrBlank() && !trialPassword.isNullOrBlank()) {
        signingConfigs {
            create("eliteTrial") {
                storeFile = file(trialKeystore)
                storePassword = trialPassword
                keyAlias = "elite-trial"
                keyPassword = trialPassword
            }
        }
    }

    buildTypes {
        profile {
            signingConfig = signingConfigs.findByName("eliteTrial")
                ?: signingConfigs.getByName("debug")
        }
        release {
            signingConfig = signingConfigs.findByName("eliteTrial")
                ?: signingConfigs.getByName("debug")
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
