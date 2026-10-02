plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.uad.fitcloud_flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.uad.fitcloud_flutter"
        // SDK FitCloud menuntut minSdk 26; nilai bawaan Flutter lebih rendah.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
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

flutter {
    source = "../.."
}

// Versi SDK FitCloud. 3.0.2.4 adalah rilis stabil terakhir menurut
// metadata Maven vendor (diperiksa 7 Agustus 2026).
val wearKitVersion = "3.0.2.4"

dependencies {
    implementation("com.topstep.wearkit:sdk-base:$wearKitVersion")
    implementation("com.topstep.wearkit:sdk-fitcloud:$wearKitVersion")

    // Dependensi yang diminta dokumentasi SDK.
    implementation("androidx.annotation:annotation:1.8.2")
    implementation("androidx.palette:palette-ktx:1.0.0")
    implementation("com.jakewharton.timber:timber:5.0.1")
    implementation("io.reactivex.rxjava3:rxjava:3.1.8")
    implementation("io.reactivex.rxjava3:rxandroid:3.0.2")
    implementation("com.polidea.rxandroidble3:rxandroidble:1.17.2")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
}
