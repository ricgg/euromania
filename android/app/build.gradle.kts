import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Built with --dart-define=STORE=true: for Google Play, without updating itself and signed with the key in key.properties.
val shop = (findProperty("dart-defines") as String? ?: "").split(",").filter { it.isNotEmpty() }.any { String(Base64.getDecoder().decode(it)) == "STORE=true" }
val uploadKey = Properties().apply { rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) } }

android {
    namespace = "app.euromania"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.euromania"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (shop && uploadKey.isNotEmpty()) create("upload") {
            storeFile = file(uploadKey.getProperty("storeFile")); storePassword = uploadKey.getProperty("storePassword")
            keyAlias = uploadKey.getProperty("keyAlias"); keyPassword = uploadKey.getProperty("keyPassword")
        }
    }

    if (!shop) sourceSets.getByName("release").manifest.srcFile("src/selfupdate/AndroidManifest.xml")

    buildTypes {
        debug {
            // Installs beside the real app, with its own data.
            applicationIdSuffix = ".debug"
        }
        release {
            // The versions on GitHub keep the debug key: with another, phones that have the app would not take the update.
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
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
