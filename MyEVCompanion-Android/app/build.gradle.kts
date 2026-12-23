plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.myevcompanion.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.myevcompanion.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            ndk {
                debugSymbolLevel = "FULL"
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.05.00")
    val firebaseBom = platform("com.google.firebase:firebase-bom:34.11.0")
    implementation(composeBom)
    implementation(firebaseBom)

    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.activity:activity-compose:1.9.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.1")

    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    implementation("androidx.navigation:navigation-compose:2.10.2")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.1")
    implementation("com.google.android.gms:play-services-ads:25.5.0")
    // Unity Ads bidding through Google mediation. The adapter does not bundle the
    // Unity Ads SDK, so both are listed; keep their versions in step.
    implementation("com.unity3d.ads:unity-ads:4.22.0")
    implementation("com.google.ads.mediation:unity:4.22.0.0")
    // InMobi bidding through Google mediation; the adapter also pulls in
    // the InMobi SDK, listed here so its version is visible.
    implementation("com.inmobi.monetization:inmobi-ads-kotlin:11.5.1")
    implementation("com.google.ads.mediation:inmobi:11.5.1.0")
    // Liftoff Monetize (Vungle) bidding through Google mediation; the adapter
    // also pulls in the Vungle SDK, listed here so its version is visible.
    implementation("com.vungle:vungle-ads:7.8.0")
    implementation("com.google.ads.mediation:vungle:7.8.0.0")
    implementation("com.google.android.ump:user-messaging-platform:3.1.0")
    implementation("com.android.billingclient:billing:8.3.0")
    implementation("com.google.firebase:firebase-analytics")

    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
