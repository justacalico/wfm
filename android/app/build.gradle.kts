import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProps = Properties()
val signingPropsFile = rootProject.file("key.properties")
if (signingPropsFile.exists()) {
    signingPropsFile.inputStream().use { signingProps.load(it) }
}

fun signingProp(name: String): String =
    signingProps.getProperty(name)
        ?: System.getenv("WFM_${name.uppercase()}") ?: ""

val signedRelease = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { signingProp(it).isNotEmpty() }

android {
    namespace = "gitlab.httpanimations.wfm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "gitlab.httpanimations.wfm"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = signingProp("keyAlias")
            keyPassword = signingProp("keyPassword")
            storePassword = signingProp("storePassword")
            val storePath = signingProp("storeFile")
            storeFile = if (storePath.isEmpty()) {
                null
            } else {
                file(storePath).let {
                    if (it.isAbsolute || it.exists()) it else rootProject.file(storePath)
                }
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (signedRelease) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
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
