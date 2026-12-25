import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Read the CI-provided signing material, if it is there.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val stableKeyAvailable = keystorePropertiesFile.exists()
if (stableKeyAvailable) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    // The lint that runs for release builds (lintVitalRelease) crashes inside
    // the lint tool's own JavaDoc parser while reading image_picker_android:
    // "Unexpected failure during lint analysis (this is a bug in lint)". It
    // analyses, it does not build, and the app's own analysis runs in the
    // pipeline (flutter analyze + flutter test), so release builds skip it
    // rather than fail on a tool bug.
    lint {
        checkReleaseBuilds = false
    }

    namespace = "com.hessa.hessa_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hessa.hessa_app"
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

    // One stable signing key. Android refuses to install an update whose
    // certificate differs from the installed app, so every published APK has to
    // be signed with the same key - a per-run debug keystore would break the
    // in-app updater on every device. The keystore and android/key.properties
    // are written by CI from repo secrets and are never committed; when they are
    // absent (a plain local checkout) the build falls back to the debug key.
    signingConfigs {
        if (stableKeyAvailable) {
            create("stable") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (stableKeyAvailable) {
                signingConfigs.getByName("stable")
            } else {
                signingConfigs.getByName("debug")
            }
        }
        debug {
            // The published APK is a debug build, so it has to carry the stable
            // certificate too, otherwise an update cannot install over it.
            if (stableKeyAvailable) {
                signingConfig = signingConfigs.getByName("stable")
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
