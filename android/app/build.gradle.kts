import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. Each value comes from an environment variable first, then from a
// key.properties file. The key never lives in the repository (see docs/RELEASE.md):
//   AURORA_KEYSTORE_FILE      absolute path to the .jks keystore
//   AURORA_KEYSTORE_PASSWORD  keystore password (also used for the key)
//   AURORA_KEY_ALIAS          alias of the key inside the keystore
//   AURORA_KEY_PASSWORD       optional, only if the key has its own password
// key.properties (keys: storeFile, storePassword, keyAlias, keyPassword) is read from the
// path in AURORA_KEY_PROPERTIES, or else from android/key.properties. That file is git-ignored.
val keystoreProperties = Properties()
val keystorePropertiesFile: File = System.getenv("AURORA_KEY_PROPERTIES")
    ?.takeIf { it.isNotBlank() }
    ?.let { File(it) }
    ?: rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun releaseSetting(envName: String, propertyName: String): String? =
    System.getenv(envName)?.takeIf { it.isNotBlank() }
        ?: keystoreProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }

val releaseStoreFile: File? = releaseSetting("AURORA_KEYSTORE_FILE", "storeFile")?.let { File(it) }
val releaseStorePassword: String? = releaseSetting("AURORA_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias: String? = releaseSetting("AURORA_KEY_ALIAS", "keyAlias")
val releaseKeyPassword: String? = releaseSetting("AURORA_KEY_PASSWORD", "keyPassword") ?: releaseStorePassword
val hasReleaseKeystore: Boolean =
    releaseStoreFile?.isFile == true && releaseStorePassword != null && releaseKeyAlias != null

android {
    namespace = "com.skltn.aurora"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.skltn.aurora"
        minSdk = 26
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Never falls back to the debug key. Without the settings above, the release
            // build stops before it starts (see the check below).
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

// Stops any release build (assembleRelease, bundleRelease, ...) that has no signing key,
// with a message, instead of producing an unsigned or debug-signed APK.
gradle.taskGraph.whenReady {
    val releaseRequested = allTasks.any { task ->
        task.project == project && task.name.contains("Release", ignoreCase = true)
    }
    if (releaseRequested && !hasReleaseKeystore) {
        throw GradleException(
            "Aurora release build needs a signing key, and none is set. Set AURORA_KEYSTORE_FILE, " +
                "AURORA_KEYSTORE_PASSWORD and AURORA_KEY_ALIAS, or create android/key.properties. " +
                "See docs/RELEASE.md. Nothing was built.",
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
