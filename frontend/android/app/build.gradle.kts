import java.io.File
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun loadEnvVariables(vararg candidateFiles: File): Map<String, String> {
    val envFile = candidateFiles.firstOrNull { it.isFile } ?: return emptyMap()
    val values = mutableMapOf<String, String>()
    envFile.forEachLine { rawLine ->
        val line = rawLine.trim()
        if (line.isEmpty() || line.startsWith("#")) return@forEachLine
        val separatorIndex = line.indexOf('=')
        if (separatorIndex <= 0) return@forEachLine
        val key = line.substring(0, separatorIndex).trim()
        var value = line.substring(separatorIndex + 1).trim()
        if (value.length >= 2 &&
            ((value.startsWith("\"") && value.endsWith("\"")) ||
                (value.startsWith("'") && value.endsWith("'")))
        ) {
            value = value.substring(1, value.length - 1)
        }
        values[key] = value
    }
    return values
}

val envVars = loadEnvVariables(
    rootProject.file("../../.env"),
    rootProject.file(".env"),
)

fun getEnvOrProperty(key: String): String? =
    envVars[key]?.takeIf { it.isNotBlank() }
        ?: System.getenv(key)?.takeIf { it.isNotBlank() }

// Resolve keystore path from repo root first, then android/, then app/ or absolute path.
fun resolveKeystoreFile(rawPath: String): File {
    val directFile = File(rawPath)
    if (directFile.isAbsolute) return directFile
    val candidates = listOf(
        rootProject.file("../../$rawPath"),
        rootProject.file(rawPath),
        file(rawPath),
    )
    return candidates.firstOrNull { it.exists() && it.isFile }
        ?: rootProject.file("../../$rawPath")
}

android {
    namespace = "com.vn.hifi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.vn.hifi"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keystorePath = getEnvOrProperty("ANDROID_KEYSTORE_PATH")
    val keystorePassword = getEnvOrProperty("ANDROID_KEYSTORE_PASSWORD")
    val keyAliasName = getEnvOrProperty("ANDROID_KEY_ALIAS")
    val keyAliasPassword = getEnvOrProperty("ANDROID_KEY_PASSWORD")
    val keystoreFile = keystorePath?.let(::resolveKeystoreFile)
    val hasReleaseSigning = keystoreFile != null &&
        keystoreFile.isFile &&
        keystorePassword != null &&
        keyAliasName != null &&
        keyAliasPassword != null

    signingConfigs {
        create("release") {
            if (hasReleaseSigning) {
                storeFile = keystoreFile
                storePassword = keystorePassword
                keyAlias = keyAliasName
                keyPassword = keyAliasPassword
            }
        }
    }

    buildTypes {
        release {
            ndk {
                debugSymbolLevel = "SYMBOL_TABLE"
            }
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            } else if (gradle.startParameter.taskNames.any {
                    it.contains("Release", ignoreCase = true)
                }
            ) {
                throw GradleException("Missing release keystore configuration in .env")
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

dependencies {
    implementation("com.google.android.play:app-update-ktx:2.1.0")
}
