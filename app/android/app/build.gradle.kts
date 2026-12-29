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

val productionSigning = listOf("NULL_SIGNING_STORE_FILE", "NULL_SIGNING_STORE_PASSWORD",
    "NULL_SIGNING_KEY_ALIAS", "NULL_SIGNING_KEY_PASSWORD").associateWith {
    providers.environmentVariable(it).orNull
}
val hasProductionSigning = productionSigning.values.all { !it.isNullOrBlank() }
val releaseRequested = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
if (releaseRequested) {
    require(!syntheticFixture && !hardeningFixture) { "Fixture APKs cannot be production releases." }
    require(hasProductionSigning) { "Production signing configuration is required. Debug signing is not a release fallback." }
    require(file(productionSigning.getValue("NULL_SIGNING_STORE_FILE")!!).isFile) { "Production signing store is unavailable." }
}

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

    signingConfigs {
        if (hasProductionSigning) {
            create("nullProduction") {
                storeFile = file(productionSigning.getValue("NULL_SIGNING_STORE_FILE")!!)
                storePassword = productionSigning.getValue("NULL_SIGNING_STORE_PASSWORD")
                keyAlias = productionSigning.getValue("NULL_SIGNING_KEY_ALIAS")
                keyPassword = productionSigning.getValue("NULL_SIGNING_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        getByName("debug") {
            if (!syntheticFixture && !hardeningFixture) {
                manifestPlaceholders["nullAppLabel"] = "NULL preview"
            }
        }
        release {
            applicationIdSuffix = ".release"
            signingConfig = signingConfigs.findByName("nullProduction")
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
