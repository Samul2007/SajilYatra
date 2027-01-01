plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The local file is excluded from Git. Builds without it can still use a
// --dart-define or the TOMTOM_API_KEY environment variable.
val localSecretsFile = rootProject.file("../secrets.local.json")
val localTomTomKey = providers.environmentVariable("TOMTOM_API_KEY").orNull
    ?: if (localSecretsFile.isFile) {
        val settings = groovy.json.JsonSlurper().parse(localSecretsFile) as Map<*, *>
        settings["TOMTOM_API_KEY"] as? String ?: ""
    } else ""
require(localTomTomKey.isEmpty() || localTomTomKey.matches(Regex("[A-Za-z0-9_-]+"))) {
    "TOMTOM_API_KEY must contain only letters, numbers, underscores or hyphens"
}

android {
    namespace = "com.example.sajilyatra.sajilyatra"
    compileSdk = 37 // flutter_local_notifications needs it (US 9.4)
    ndkVersion = "30.0.16248370"

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true // for scheduled notifications
    }

    defaultConfig {
        buildConfigField("String", "TOMTOM_API_KEY", "\"$localTomTomKey\"")
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.sajilyatra.sajilyatra"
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Reads Nepali letters on number plates (US 3.7).
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
}

flutter {
    source = "../.."
}
