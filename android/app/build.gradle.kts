import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// How a release is signed ----------------------------------------------------------------------
//
// For Google Play: your own upload key, described in android/key.properties, which git ignores.
// android/key.properties.example shows what stands in it.
//
// For trying the app on a phone: --android-project-arg=test-build=true signs with Android's debug
// key instead. It has to be asked for by name, so a store build can never end up with that key.
val uploadKeyFile = rootProject.file("key.properties")
val uploadKey = Properties().apply { if (uploadKeyFile.exists()) uploadKeyFile.reader().use { load(it) } }
val testBuild = project.findProperty("test-build")?.toString() == "true"

/** What stands in the way of signing for the store, or null when nothing does. */
fun uploadKeyProblem(): String? {
    if (!uploadKeyFile.exists()) return "android/key.properties is missing."
    val empty = listOf("storeFile", "storePassword", "keyAlias", "keyPassword").filter { uploadKey.getProperty(it).isNullOrBlank() }
    if (empty.isNotEmpty()) return "android/key.properties has no ${empty.joinToString(", ")}."
    val store = rootProject.file(uploadKey.getProperty("storeFile"))
    if (!store.isFile) return "The key file named in android/key.properties isn't there: $store"
    if (uploadKey.getProperty("keyAlias").equals("androiddebugkey", ignoreCase = true)) return "android/key.properties names Android's debug key, which Google Play refuses."
    return null
}

// Asked only when a release is really built, so that running and testing the app need no key.
gradle.taskGraph.whenReady {
    val release = allTasks.filter { it.project == project }.map { it.name }.toSet()
    val bundle = "bundleRelease" in release
    if (!bundle && "assembleRelease" !in release && "packageRelease" !in release) return@whenReady
    if (testBuild) {
        if (bundle) throw GradleException("A test build is signed with Android's debug key, so it can't be a store bundle. Leave out test-build=true.")
        return@whenReady
    }
    uploadKeyProblem()?.let {
        throw GradleException(
            "This release can't be signed for Google Play. $it\n" +
                "  For the store: see \"Signing for Google Play\" in README.md.\n" +
                "  Only to try the app on a phone: flutter build apk --release --android-project-arg=test-build=true",
        )
    }
}

android {
    namespace = "com.elshaibi.qurani"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.elshaibi.qurani"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Only for trying the app with the stand-in server: --android-project-arg=cleartext=true
        manifestPlaceholders["cleartext"] = project.findProperty("cleartext")?.toString() ?: "false"
    }

    signingConfigs {
        create("upload") {
            if (uploadKeyProblem() == null) {
                storeFile = rootProject.file(uploadKey.getProperty("storeFile"))
                storePassword = uploadKey.getProperty("storePassword")
                keyAlias = uploadKey.getProperty("keyAlias")
                keyPassword = uploadKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (testBuild) "debug" else "upload")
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
