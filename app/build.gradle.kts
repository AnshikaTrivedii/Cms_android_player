plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
    alias(libs.plugins.hilt.android)
    alias(libs.plugins.ksp)
}

import java.io.File

val signingVariableNames = listOf(
    "ORION_RELEASE_KEYSTORE_PATH",
    "ORION_RELEASE_STORE_PASSWORD",
    "ORION_RELEASE_KEY_ALIAS",
    "ORION_RELEASE_KEY_PASSWORD",
)
val signingValues = signingVariableNames.associateWith { System.getenv(it)?.takeIf(String::isNotBlank) }

fun requireReleaseSigning() {
    val missing = signingVariableNames.filter { signingValues[it] == null }
    check(missing.isEmpty()) {
        "Production release signing is missing environment variables: ${missing.joinToString()}. See docs/production-release.md."
    }
    val keystore = File(signingValues.getValue("ORION_RELEASE_KEYSTORE_PATH")!!)
    check(keystore.isAbsolute && keystore.isFile) {
        "ORION_RELEASE_KEYSTORE_PATH must point to an existing absolute keystore file outside this repository."
    }
    check(!keystore.canonicalFile.toPath().startsWith(rootProject.projectDir.canonicalFile.toPath())) {
        "The production keystore must be stored outside this repository."
    }
    check(signingValues.getValue("ORION_RELEASE_KEY_ALIAS") == "orion-player-prod") {
        "ORION_RELEASE_KEY_ALIAS must be orion-player-prod."
    }
}

val explicitProductionRelease = gradle.startParameter.taskNames.any { task ->
    val name = task.substringAfterLast(':')
    (name.endsWith("Release", ignoreCase = true) && !name.endsWith("DevRelease", ignoreCase = true)) ||
        name.equals("assemble", ignoreCase = true) || name.equals("build", ignoreCase = true)
}
if (explicitProductionRelease) requireReleaseSigning()

android {
    namespace = "com.orion.player"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.orion.player"
        minSdk = 24
        targetSdk = 35
        versionCode = 72
        versionName = "1.0.71"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        // Default backend URL — override via BuildConfig or build flavors
        buildConfigField("String", "BASE_URL", "\"https://d1i9m5txth9eo7.cloudfront.net/api/\"")
    }

    signingConfigs {
        create("release") {
            if (signingVariableNames.all { signingValues[it] != null }) {
                keyAlias = signingValues.getValue("ORION_RELEASE_KEY_ALIAS")
                keyPassword = signingValues.getValue("ORION_RELEASE_KEY_PASSWORD")
                storeFile = file(signingValues.getValue("ORION_RELEASE_KEYSTORE_PATH")!!)
                storePassword = signingValues.getValue("ORION_RELEASE_STORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            isMinifyEnabled = false
            buildConfigField("String", "BASE_URL", "\"http://10.0.3.2:3001/api/\"")
        }
    }

    testOptions {
        animationsDisabled = true
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }


    buildFeatures {
        compose = true
        buildConfig = true
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst { requireReleaseSigning() }
}

dependencies {
    // Core Library Desugaring (java.time support on API < 26)
    coreLibraryDesugaring(libs.desugar.jdk.libs)

    // AndroidX Core
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)

    // Compose BOM
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.extended)
    debugImplementation(libs.androidx.compose.ui.tooling)

    // Lifecycle
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)

    // Navigation
    implementation(libs.androidx.navigation.compose)

    // Hilt
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
    implementation(libs.hilt.navigation.compose)

    // Room
    implementation(libs.room.runtime)
    implementation(libs.room.ktx)
    ksp(libs.room.compiler)

    // Retrofit + OkHttp
    implementation(libs.retrofit)
    implementation(libs.retrofit.converter.gson)
    implementation(libs.okhttp)
    implementation(libs.okhttp.logging.interceptor)

    // Gson
    implementation(libs.gson)

    // Media3 (ExoPlayer)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.ui)

    // Coil (Image loading)
    implementation(libs.coil.compose)

    // Security (EncryptedSharedPreferences)
    implementation(libs.security.crypto)

    // Coroutines
    implementation(libs.kotlinx.coroutines.android)

    testImplementation("junit:junit:4.13.2")

    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
