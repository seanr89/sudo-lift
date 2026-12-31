import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.reader(Charsets.UTF_8).use { keystoreProperties.load(it) }
}

fun resolveKeystoreFile(path: String?): File? {
    if (path.isNullOrBlank()) return null
    val candidate = File(path)
    if (candidate.isAbsolute) return candidate
    val inApp = file(path)
    if (inApp.exists()) return inApp
    val inRoot = rootProject.file(path)
    if (inRoot.exists()) return inRoot
    val inAppFromRoot = rootProject.file("app/$path")
    if (inAppFromRoot.exists()) return inAppFromRoot
    return inApp
}

android {
    namespace = "com.sudolift.sudo_lift"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.sudolift.app"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        multiDexEnabled = true
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = System.getenv("KEY_ALIAS")
                ?: System.getenv("ANDROID_KEY_ALIAS")
                ?: keystoreProperties["keyAlias"] as String?
            keyPassword = System.getenv("KEY_PASSWORD")
                ?: System.getenv("ANDROID_KEY_PASSWORD")
                ?: keystoreProperties["keyPassword"] as String?
            val storeFilePath = System.getenv("KEYSTORE_PATH")
                ?: System.getenv("ANDROID_KEYSTORE_PATH")
                ?: keystoreProperties["storeFile"] as String?
            storeFile = resolveKeystoreFile(storeFilePath)
            storePassword = System.getenv("STORE_PASSWORD")
                ?: System.getenv("ANDROID_KEYSTORE_PASSWORD")
                ?: keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            val releaseSigning = signingConfigs.getByName("release")
            val hasKeystore = releaseSigning.storeFile?.exists() == true
            val hasAlias = !releaseSigning.keyAlias.isNullOrEmpty()
            val hasStorePassword = !releaseSigning.storePassword.isNullOrEmpty()
            val hasKeyPassword = !releaseSigning.keyPassword.isNullOrEmpty()
            val isReleaseSigningConfigured =
                hasKeystore && hasAlias && hasStorePassword && hasKeyPassword

            signingConfig = if (isReleaseSigningConfigured) {
                releaseSigning
            } else {
                logger.warn(
                    "WARNING: Release signing credentials or keystore not found; " +
                        "falling back to debug signing config.",
                )
                signingConfigs.getByName("debug")
            }
        }
        debug {
            signingConfig = signingConfigs.getByName("debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
