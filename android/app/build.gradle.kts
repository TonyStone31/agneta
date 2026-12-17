import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "us.tonystone.agneta"
    buildFeatures { buildConfig = true }
    compileSdk = 35

    defaultConfig {
        applicationId = "us.tonystone.agneta"
        minSdk = 31          // Android 12, the first with the Bluetooth permissions used here
        targetSdk = 35
        versionName = file("src/main/assets/version").readText().trim()
        versionCode = versionName!!.split(".").fold(0) { code, part -> code * 100 + part.toInt() }
    }

    // the key lives outside the project; see make-release-key.sh
    val signingFile = System.getenv("AGNETA_SIGNING")?.let(::File) ?: rootProject.file("signing.properties")
    val signingValues = Properties()
    if (signingFile.isFile) signingFile.inputStream().use(signingValues::load)

    signingConfigs {
        if (signingFile.isFile) create("permanent") {
            storeFile = signingFile.absoluteFile.parentFile.resolve(signingValues.getProperty("storeFile"))
            storePassword = signingValues.getProperty("storePassword")
            keyAlias = signingValues.getProperty("keyAlias")
            keyPassword = signingValues.getProperty("keyPassword")
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".test"
        }
        release {
            isMinifyEnabled = false
            signingConfig = if (signingFile.isFile) signingConfigs.getByName("permanent") else null
        }
    }

    // Apple's list of the pages for changing a password, which the desktop has too
    sourceSets.getByName("main").assets.srcDir("../../src/apple")

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}
