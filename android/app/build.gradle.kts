plugins {
    id("com.android.application")  // AGP 9: Kotlin sudah bawaan
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.keconnect.android"
    compileSdk = 37
    defaultConfig {
        applicationId = "com.keconnect.android"
        minSdk = 26
        targetSdk = 36
        versionCode = 4  // naikkan setiap rilis: Mac memasang ulang bila versi di HP lebih lama
        versionName = "0.15.1"
    }
    buildFeatures { compose = true }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.02.01"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.8.2")
    implementation("androidx.core:core-ktx:1.16.0")
}
