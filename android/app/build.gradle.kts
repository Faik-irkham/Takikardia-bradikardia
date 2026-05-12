import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties()
if (keyPropertiesFile.exists()) {
    keyProperties.load(FileInputStream(keyPropertiesFile))
}

android {
    namespace = "com.example.health_data"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    signingConfigs {
        create("release") {
            keyAlias = keyProperties["keyAlias"] as String
            keyPassword = keyProperties["keyPassword"] as String
            storeFile = file(keyProperties["storeFile"] as String)
            storePassword = keyProperties["storePassword"] as String
        }
    }

    defaultConfig {
        applicationId = "com.example.health_data"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("release")
        }
        release {
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    // Core library desugaring untuk flutter_local_notifications 21.x.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // ─── Google Health Connect ─────────────────────────────────────────────
    implementation("androidx.health.connect:connect-client:1.1.0-rc01")
    // ──────────────────────────────────────────────────────────────────────

    // ─── FitCloud SDK (dinonaktifkan, diganti Google Health Connect) ───────
    // implementation("androidx.lifecycle:lifecycle-process:2.8.4")
    // implementation("com.topstep.wearkit:sdk-base:3.0.2")
    // implementation("com.topstep.wearkit:sdk-fitcloud:3.0.2")
    // ──────────────────────────────────────────────────────────────────────
}

flutter {
    source = "../.."
}
