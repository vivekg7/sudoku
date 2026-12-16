import java.io.FileInputStream
import java.util.Properties

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// Release builds must be signed with the upload key from key.properties.
// Signing them with the debug key instead used to happen silently, and
// produced an APK/AAB that Play rejects and that cannot update an
// installed release. For local release builds without the key (e.g. to
// inspect the merged manifest or measure size), opt in explicitly:
//   ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release
// (`flutter build` does not forward -P flags; Gradle reads
// ORG_GRADLE_PROJECT_* environment variables as project properties.)
val allowDebugSigning =
    (findProperty("allowDebugSigning") as String?)?.toBoolean() == true

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.crylo.sudoku"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.crylo.sudoku"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig =
                when {
                    keystorePropertiesFile.exists() -> signingConfigs.getByName("release")
                    allowDebugSigning -> signingConfigs.getByName("debug")
                    else -> null
                }
        }
    }
}

// Without a signing config AGP would quietly build an unsigned release,
// which `flutter build` then fails to find with a confusing message. Fail
// up front, and only when a release artifact is actually requested, so
// debug builds and IDE sync keep working without the key.
if (!keystorePropertiesFile.exists() && !allowDebugSigning) {
    gradle.taskGraph.whenReady {
        val releaseTask =
            allTasks.firstOrNull {
                it.project == project &&
                    (it.name == "packageRelease" || it.name == "bundleRelease")
            }
        if (releaseTask != null) {
            throw GradleException(
                "Release signing is not configured: ${keystorePropertiesFile.path} " +
                    "is missing, so ${releaseTask.name} cannot sign with the upload key. " +
                    "Restore key.properties (see README, \"Android release signing\"), " +
                    "or for a local test build that must never be uploaded, set " +
                    "ORG_GRADLE_PROJECT_allowDebugSigning=true to sign with the debug key.",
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
