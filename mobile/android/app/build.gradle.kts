plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// FILLYYY_TEST=1 (set only by the GitHub workflow) builds "Fillyyy Test", a separate app
// (dev.tokentitans.fillyyy.test) that installs next to the demo app instead of replacing it.
// Laptop builds don't set it, so they stay "Fillyyy" exactly as before.
val fillyyyTest = System.getenv("FILLYYY_TEST") == "1"

android {
    namespace = "dev.tokentitans.fillyyy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.tokentitans.fillyyy"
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
        manifestPlaceholders["appLabel"] = if (fillyyyTest) "Fillyyy Test" else "Fillyyy"
        if (fillyyyTest) applicationIdSuffix = ".test"
    }

    // GitHub test builds skip the release lint check, which crashed inside a plugin
    // (image_picker_android) on GitHub's machine. It doesn't change the app itself.
    lint {
        checkReleaseBuilds = !fillyyyTest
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
