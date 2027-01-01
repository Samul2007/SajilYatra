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

val aiSecretsFile = rootProject.file("../ai_secrets.json")
val aiSettings = if (aiSecretsFile.isFile) {
    groovy.json.JsonSlurper().parse(aiSecretsFile) as Map<*, *>
} else emptyMap<Any, Any>()
val localAiUrl = aiSettings["AI_URL"] as? String ?: ""
val localAiToken = aiSettings["AI_TOKEN"] as? String ?: ""

android {
    namespace = "com.example.sajilyatra.sajilyatra"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        buildConfigField("String", "TOMTOM_API_KEY", "\"$localTomTomKey\"")
        buildConfigField("String", "AI_URL", groovy.json.JsonOutput.toJson(localAiUrl))
        buildConfigField("String", "AI_TOKEN", groovy.json.JsonOutput.toJson(localAiToken))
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
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

dependencies {
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

