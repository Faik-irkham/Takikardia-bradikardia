plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.uad.fitcloudspike"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.uad.fitcloudspike"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "0.1"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        viewBinding = false
    }
}

// Versi SDK FitCloud. 3.0.2.4 adalah rilis stabil terakhir
// (metadata Maven diperiksa 7 Agustus 2026).
val wearKitVersion = "3.0.2.4"

dependencies {
    implementation("com.topstep.wearkit:sdk-base:$wearKitVersion")
    implementation("com.topstep.wearkit:sdk-fitcloud:$wearKitVersion")

    // Dependensi yang diminta dokumentasi SDK.
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.annotation:annotation:1.8.2")
    implementation("androidx.palette:palette-ktx:1.0.0")
    implementation("com.jakewharton.timber:timber:5.0.1")
    implementation("io.reactivex.rxjava3:rxjava:3.1.8")
    implementation("io.reactivex.rxjava3:rxandroid:3.0.2")
    implementation("com.polidea.rxandroidble3:rxandroidble:1.17.2")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
}
