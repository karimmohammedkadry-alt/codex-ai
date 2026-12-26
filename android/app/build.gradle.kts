plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is enabled only when an upload keystore is explicitly configured.
// Values may be supplied through Gradle properties or environment variables.
val codexStoreFile = providers.gradleProperty("CODEX_UPLOAD_STORE_FILE").orNull
    ?: System.getenv("CODEX_UPLOAD_STORE_FILE")
val codexStorePassword = providers.gradleProperty("CODEX_UPLOAD_STORE_PASSWORD").orNull
    ?: System.getenv("CODEX_UPLOAD_STORE_PASSWORD")
val codexKeyAlias = providers.gradleProperty("CODEX_UPLOAD_KEY_ALIAS").orNull
    ?: System.getenv("CODEX_UPLOAD_KEY_ALIAS")
val codexKeyPassword = providers.gradleProperty("CODEX_UPLOAD_KEY_PASSWORD").orNull
    ?: System.getenv("CODEX_UPLOAD_KEY_PASSWORD")
val hasCodexReleaseSigning = listOf(
    codexStoreFile,
    codexStorePassword,
    codexKeyAlias,
    codexKeyPassword,
).all { !it.isNullOrBlank() }

android {
    namespace = "com.example.codex_system"
    // Keep aligned with AndroidX plugin requirements (flutter_plugin_android_lifecycle needs API 36+).
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.codex_system"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // local_auth 3.x requires Android API 24 or newer.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (hasCodexReleaseSigning) {
        signingConfigs {
            create("codexRelease") {
                storeFile = file(codexStoreFile!!)
                storePassword = codexStorePassword
                keyAlias = codexKeyAlias
                keyPassword = codexKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Never sign a distributable release with the public debug key.
            // Without an upload keystore, Gradle produces an unsigned release artifact.
            if (hasCodexReleaseSigning) {
                signingConfig = signingConfigs.getByName("codexRelease")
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
