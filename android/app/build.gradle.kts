import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val publicGoogleDir = sequenceOf(
    File("/Volumes/MacintoshData/Work/MY/Project/publicinfo/google"),
    rootProject.file("../../publicinfo/google"),
    rootProject.file("../../../publicinfo/google")
).firstOrNull { it.isDirectory }

fun resolveStoreFile(pathStr: String): File {
    val raw = File(pathStr)
    return sequenceOf(
        raw,
        rootProject.file(pathStr),
        rootProject.file("../$pathStr"),
        publicGoogleDir?.let { File(it, pathStr) }
    ).filterNotNull().firstOrNull { it.exists() } ?: raw
}

val releaseKey = sequenceOf(
    rootProject.file("key.properties"),
    rootProject.file("../key.properties"),
    publicGoogleDir?.let { File(it, "key.properties") }
).filterNotNull().firstOrNull { it.exists() }

val releaseProperties = Properties().apply {
    if (releaseKey != null && releaseKey.exists()) {
        releaseKey.inputStream().use { load(it) }
    }
}

val debugKey = sequenceOf(
    rootProject.file("key_debug.properties"),
    rootProject.file("../key_debug.properties"),
    publicGoogleDir?.let { File(it, "key_debug.properties") }
).filterNotNull().firstOrNull { it.exists() }

val debugProperties = Properties().apply {
    if (debugKey != null && debugKey.exists()) {
        debugKey.inputStream().use { load(it) }
    }
}

val envKeystore = System.getenv("ANDROID_KEYSTORE_PATH")
val envStorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
val envKeyAlias = System.getenv("ANDROID_KEY_ALIAS")
val envKeyPassword = System.getenv("ANDROID_KEY_PASSWORD")
val hasEnvSigning = !envKeystore.isNullOrBlank() && File(envKeystore).exists()

android {
    namespace = "com.never88gone.antigravitymobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.never88gone.antigravitymobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        val hasEnvFull = hasEnvSigning &&
            !envStorePassword.isNullOrBlank() &&
            !envKeyAlias.isNullOrBlank() &&
            !envKeyPassword.isNullOrBlank()
        val hasPropSigning = releaseKey != null && releaseKey.exists() &&
            !releaseProperties.getProperty("storeFile").isNullOrBlank() &&
            !releaseProperties.getProperty("storePassword").isNullOrBlank() &&
            !releaseProperties.getProperty("keyAlias").isNullOrBlank() &&
            !releaseProperties.getProperty("keyPassword").isNullOrBlank()

        if (hasEnvFull || hasPropSigning) {
            val storeFileResolved = if (hasEnvFull) {
                File(envKeystore!!)
            } else {
                resolveStoreFile(releaseProperties.getProperty("storeFile"))
            }
            val storePass = if (hasEnvFull) envStorePassword!! else releaseProperties.getProperty("storePassword")
            val alias = if (hasEnvFull) envKeyAlias!! else releaseProperties.getProperty("keyAlias")
            val keyPass = if (hasEnvFull) envKeyPassword!! else releaseProperties.getProperty("keyPassword")

            create("release") {
                storeFile = storeFileResolved
                storePassword = storePass
                keyAlias = alias
                keyPassword = keyPass
            }
        }

        if (debugKey != null && debugKey.exists()) {
            val debugStorePath = debugProperties.getProperty("storeFile")
            val debugStorePass = debugProperties.getProperty("storePassword")
            val debugAlias = debugProperties.getProperty("keyAlias")
            val debugKeyPass = debugProperties.getProperty("keyPassword")
            if (!debugStorePath.isNullOrBlank() &&
                !debugStorePass.isNullOrBlank() &&
                !debugAlias.isNullOrBlank() &&
                !debugKeyPass.isNullOrBlank()
            ) {
                val debugStoreResolved = resolveStoreFile(debugStorePath)
                if (debugStoreResolved.exists()) {
                    getByName("debug") {
                        storeFile = debugStoreResolved
                        storePassword = debugStorePass
                        keyAlias = debugAlias
                        keyPassword = debugKeyPass
                    }
                }
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
