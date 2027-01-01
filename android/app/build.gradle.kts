import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, if provided by CI in android/key.properties.
// Loaded at script top level so `rootProject` and plain control flow
// are used outside any DSL receiver block.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
// Elite-perf: signing is FAIL-CLOSED. A present-but-incomplete
// key.properties is a configuration error (never print values), and
// any release-variant task without a complete key fails instead of
// silently falling back to the debug key — a debug-signed "release"
// APK must never be mistaken for a real release. Trial builds use
// the profile build type (debug signing, clearly labelled flavor),
// so they never need the release key.
val requiredKeyProperties =
    listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
if (keystorePropertiesFile.exists()) {
    val missing = requiredKeyProperties.filter {
        keystoreProperties.getProperty(it).isNullOrBlank()
    }
    if (missing.isNotEmpty()) {
        throw GradleException(
            "android/key.properties is incomplete (missing: " +
                missing.joinToString(", ") +
                "). Refusing to configure a release signing config."
        )
    }
    val storeFile = file(keystoreProperties.getProperty("storeFile")!!)
    if (!storeFile.exists()) {
        throw GradleException(
            "Release keystore file referenced by android/key.properties " +
                "does not exist. Refusing to configure release signing."
        )
    }
}
val hasReleaseKey = keystorePropertiesFile.exists()

if (!hasReleaseKey) {
    tasks.configureEach {
        if (name.contains("Release") && !name.contains("lint", true)) {
            doFirst {
                throw GradleException(
                    "Release build refused: no complete android/" +
                        "key.properties + keystore. Release signing is " +
                        "fail-closed (no debug-key fallback). For a " +
                        "trial build use: flutter build apk --profile " +
                        "--flavor eliteTrial --target-platform android-arm64"
                )
            }
        }
    }
}

val trialKeystore: String? = System.getenv("ELITE_TRIAL_KEYSTORE_PATH")
val trialPassword: String? = System.getenv("ELITE_TRIAL_KEYSTORE_PASSWORD")

android {
    namespace = "com.valor.deliveryflow"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // Stable ELITE TRIAL signing (CI secret): every trial APK is signed
    // with the same trial key so new trial builds install OVER the
    // previous trial build without uninstall. Never used for release.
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

    // Register the release signing config only when CI supplied the key.
    if (hasReleaseKey) {
        signingConfigs {
            create("release") {
                storeFile =
                    file(keystoreProperties.getProperty("storeFile")!!)
                storePassword =
                    keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications (uses java.time APIs on API < 26)
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.valor.deliveryflow"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "DeliveryFlow"
    }

    // Elite-perf trial flavor: installs BESIDE production (own
    // applicationId), is labelled ELITE TRIAL on the launcher and in
    // its version name, and ships arm64-v8a native code only.
    // Production keeps its exact applicationId/label; the main CI
    // workflow builds it explicitly with --flavor prod.
    flavorDimensions += "distribution"
    productFlavors {
        create("prod") {
            dimension = "distribution"
        }
        create("eliteTrial") {
            dimension = "distribution"
            applicationIdSuffix = ".elitetrial"
            versionNameSuffix = "-elite-trial"
            manifestPlaceholders["appLabel"] = "DeliveryFlow ELITE TRIAL"
            // ABI split is selected by CI (--split-per-abi + arm64 artifact);
            // ndk abiFilters conflicts with Flutter splits.
        }
    }

    buildTypes {
        profile {
            // Trial APKs: stable trial key when CI provides it.
            signingConfig = signingConfigs.findByName("eliteTrial")
                ?: signingConfigs.getByName("debug")
        }
        release {
            // R8 runs by default in release builds on AGP 9. Keep the Gson /
            // flutter_local_notifications rules so scheduled notifications
            // survive obfuscation (see proguard-rules.pro for the full story).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Fail-closed: release is signed ONLY with the real
            // release key. Without it, release tasks throw (see top
            // of file) instead of producing a debug-signed APK that
            // looks like a release.
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                null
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

dependencies {
    // Desugared JDK libs for core library desugaring (see compileOptions above)
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
