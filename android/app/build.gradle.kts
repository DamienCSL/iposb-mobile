plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.iposb.iposb"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.iposb.iposb"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // One APK per delivery node role: flutter build apk --flavor <name> (see scripts/build-apk.ps1).
    // "dev" keeps the original package id with every role enabled for testing.
    flavorDimensions += "app"
    productFlavors {
        val apps = linkedMapOf(
            "dev" to ("" to "IPOSB Dev"),
            "customer" to (".customer" to "IPOSB"),
            "hub" to (".hub" to "IPOSB Hub"),
            "station" to (".station" to "IPOSB Delivery Point"),
            "droppoint" to (".droppoint" to "IPOSB Drop Point"),
            "linehaul" to (".linehaul" to "IPOSB Linehaul"),
            "cargo" to (".cargo" to "IPOSB Cargo"),
            "courier" to (".courier" to "IPOSB Courier"),
        )
        apps.forEach { (flavor, cfg) ->
            create(flavor) {
                dimension = "app"
                if (cfg.first.isNotEmpty()) applicationIdSuffix = cfg.first
                resValue("string", "app_name", cfg.second)
            }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
