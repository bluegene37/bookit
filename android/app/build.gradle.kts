import java.io.FileInputStream
import java.util.Properties
// Gene - Dec, 25, 2026: import GradleException so unsigned release builds fail instead of falling back to debug keys
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Gene - December, 2, 2026: Load release signing credentials from local android/key.properties or CI env vars (never commit keystores or passwords)
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val releaseStoreFilePath: String? =
    keystoreProperties.getProperty("storeFile") ?: System.getenv("ANDROID_KEYSTORE_PATH")
val hasReleaseSigning = !releaseStoreFilePath.isNullOrBlank() && file(releaseStoreFilePath).exists()
// Gene - Dec, 25, 2026: require explicit opt-in before allowing debug signing on release builds
val allowDebugReleaseSigning =
    (project.findProperty("allowDebugReleaseSigning")?.toString()?.equals("true", ignoreCase = true) == true) ||
        (System.getenv("ALLOW_DEBUG_RELEASE_SIGNING")?.equals("true", ignoreCase = true) == true)
val isReleaseTaskRequested = gradle.startParameter.taskNames.any {
    it.contains("Release", ignoreCase = true)
}

android {
    namespace = "com.bookit.bookit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.bookit.bookit"
        /*
        minSdk = flutter.minSdkVersion
        */
        // Gene - Dec, 23, 2026: tracelet needs Android API 26 or newer
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFilePath!!)
                storePassword = keystoreProperties.getProperty("storePassword")
                    ?: System.getenv("ANDROID_KEYSTORE_PASSWORD") ?: ""
                keyAlias = keystoreProperties.getProperty("keyAlias")
                    ?: System.getenv("ANDROID_KEY_ALIAS") ?: ""
                keyPassword = keystoreProperties.getProperty("keyPassword")
                    ?: System.getenv("ANDROID_KEY_PASSWORD") ?: ""
            }
        }
    }

    buildTypes {
        release {
            /*
            signingConfig = signingConfigs.getByName("debug")
            */
            /*
            // Gene - December, 2, 2026: Use release signing keystore when configured; enable R8 code shrinking & resource shrinking
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            */
            // Gene - Dec, 25, 2026: block accidental debug-signed release bundles unless explicitly opted in
            if (isReleaseTaskRequested && !hasReleaseSigning && !allowDebugReleaseSigning) {
                throw GradleException(
                    "Release signing credentials are missing. Configure android/key.properties or ANDROID_KEYSTORE_* env vars (or pass -PallowDebugReleaseSigning=true for local-only testing).",
                )
            }
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
