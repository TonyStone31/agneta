import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "us.tonystone.agneta"
    buildFeatures { buildConfig = true }
    compileSdk = 36

    defaultConfig {
        applicationId = "us.tonystone.agneta"
        minSdk = 31          // Android 12, the first with the Bluetooth permissions used here
        targetSdk = 36
        versionName = file("src/main/assets/version").readText().trim()
        versionCode = versionName!!.split(".").fold(0) { code, part -> code * 100 + part.toInt() }
        buildConfigField("boolean", "PLAY", "false")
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
        // for Google Play: Play updates it, so it never installs an app itself (src/play drops that permission)
        create("play") {
            initWith(getByName("release"))
            buildConfigField("boolean", "PLAY", "true")
        }
    }

    // Play never takes a version code twice: its builds count ten to one of ours, plus the rebuild
    // (gradle -PplayBuild=2 for a second upload of the same version)
    androidComponents {
        onVariants(selector().withBuildType("play")) { variant ->
            val rebuild = (project.findProperty("playBuild") as String?)?.toInt() ?: 1
            variant.outputs.forEach { it.versionCode.set(defaultConfig.versionCode!! * 10 + rebuild) }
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
