import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val keyFile = rootProject.file("key.properties")
val key = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use(::load) }

fun versionCodeOf(name: String): Int {
    val (major, minor, patch) = name.split(".").map(String::toInt)
    return major * 10000 + minor * 100 + patch
}

android {
    namespace = "com.maypoint.openlauncher"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.maypoint.openlauncher"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = versionCodeOf(flutter.versionName)
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyFile.exists()) {
            create("release") {
                storeFile = file(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        val signing = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        release { signingConfig = signing }
        debug { signingConfig = signing }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}
