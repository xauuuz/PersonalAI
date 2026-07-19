import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Populated either by CI (decoding the KEYSTORE_BASE64 secret to a file and
// writing this properties file before the build) or, for a local release
// build, by copying key.properties.example yourself. Falls back to debug
// signing when absent so a fresh clone still builds. See RELEASE_SIGNING.md.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// google-services.json isn't committed (it's per-Firebase-project config,
// same treatment as key.properties above) - the google-services Gradle
// plugin hard-fails the build if applied without it, so it's only applied
// once the file actually exists. Push notifications are simply inert
// (PushNotificationService.init() no-ops) until then.
val hasFirebaseConfig = file("google-services.json").exists()

android {
    namespace = "com.orsyn.jarvis"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.orsyn.jarvis"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // A real, stable key (see RELEASE_SIGNING.md) when available -
            // debug-signing a "release" build meant every CI run used a
            // different random key (fresh ephemeral debug keystore per
            // runner), so no build could ever install as an update over
            // the last one; Android just refused with "problem parsing
            // the package" / "can't install app".
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

if (hasFirebaseConfig) {
    apply(plugin = "com.google.gms.google-services")
}
