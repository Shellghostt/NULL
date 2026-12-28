import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val fixtureDefines = providers.gradleProperty("dart-defines").orNull.orEmpty().split(",").mapNotNull {
    runCatching { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.getOrNull()
}
val syntheticFixture = fixtureDefines.contains("NULL_M6_FIXTURE=true")
val hardeningFixture = fixtureDefines.contains("NULL_M7_FIXTURE=true")
require(!(syntheticFixture && hardeningFixture)) { "Choose one isolated fixture." }

android {
    namespace = "dev.shellghost.null_vault"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.shellghost.null_vault"
        if (syntheticFixture) applicationIdSuffix = ".m6test"
        if (hardeningFixture) applicationIdSuffix = ".m7test"
        manifestPlaceholders["nullAppLabel"] = when {
            syntheticFixture -> "NULL test"
            hardeningFixture -> "NULL benchmark"
            else -> "NULL"
        }
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
