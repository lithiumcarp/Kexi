import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Generated output stays inside build/, never in source/assets or Dart defines.
// Both AES wrapping shares ship in the APK: this raises extraction cost only.
val aiPayloadDirectory = layout.buildDirectory.dir("generated/aiPayload")
val aiPayloadPath = providers.environmentVariable("AI_ENCRYPTED_PAYLOAD_FILE").orElse("")
fun requireAiPayload() {
    val source = file(aiPayloadPath.get())
    if (aiPayloadPath.get().isBlank() || !source.isFile) {
        throw org.gradle.api.GradleException("Encrypted AI payload file is required for release.")
    }
    val values = Properties().apply { source.inputStream().use { load(it) } }
    for (id in listOf("sol", "deepseek", "asr")) {
        for (suffix in listOf("a", "b", "blob")) {
            val value = values.getProperty("${id}_${suffix}").orEmpty()
            require(value.matches(Regex("[A-Za-z0-9+/=]+"))) { "Invalid encrypted AI payload" }
            val size = Base64.getDecoder().decode(value).size
            require(if (suffix == "blob") size in 29..4124 else size == 32) { "Invalid encrypted AI payload length" }
        }
    }
}
val generateAiPayload by tasks.registering {
    val output = aiPayloadDirectory.map { it.file("app/ruqiclass/carp/AiEmbeddedPayload.java") }
    if (aiPayloadPath.get().isNotBlank()) inputs.file(file(aiPayloadPath.get()))
    inputs.property("payloadPath", aiPayloadPath)
    outputs.file(output)
    doLast {
        val values = Properties()
        if (aiPayloadPath.get().isNotBlank()) {
            requireAiPayload()
            file(aiPayloadPath.get()).inputStream().use { values.load(it) }
        }
        val cases = listOf("sol", "deepseek", "asr").joinToString("\n") { id ->
            if (values.isEmpty()) "case \"$id\": return null;" else {
                val fields = listOf("a", "b", "blob").joinToString(",") {
                    "\"${values.getProperty("${id}_${it}")}\""
                }
                "case \"$id\": return new String[]{$fields};"
            }
        }
        val target = output.get().asFile
        target.parentFile.mkdirs()
        target.writeText("package app.ruqiclass.carp; final class AiEmbeddedPayload { static String[] get(String id) { switch(id) { $cases default: return null; } } }")
    }
}
tasks.named("preBuild").configure { dependsOn(generateAiPayload) }

val releaseStoreFile = System.getenv("RUQICLASS_RELEASE_STORE_FILE").orEmpty()
val releaseStorePassword = System.getenv("RUQICLASS_RELEASE_STORE_PASSWORD").orEmpty()
val releaseKeyAlias = System.getenv("RUQICLASS_RELEASE_KEY_ALIAS").orEmpty()
val releaseKeyPassword = System.getenv("RUQICLASS_RELEASE_KEY_PASSWORD").orEmpty()
val releaseValues = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
)
val releaseSigningReady = releaseValues.all { it.isNotBlank() }
val experimentalDebugSigning =
    System.getenv("RUQICLASS_EXPERIMENTAL_DEBUG_SIGNING") == "1"
val releaseTaskRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}
// Aggregate tasks such as `assemble` also include release variants.
gradle.taskGraph.whenReady {
    val includesRelease = allTasks.any { it.project == project && it.name.contains("release", ignoreCase = true) }
    if (includesRelease && !experimentalDebugSigning) {
        if (!releaseSigningReady || !file(releaseStoreFile).isFile) {
            throw org.gradle.api.GradleException("Release signing is incomplete.")
        }
        requireAiPayload()
    }
}
if (releaseTaskRequested && !experimentalDebugSigning) requireAiPayload()

if (releaseTaskRequested && releaseValues.any { it.isNotBlank() } && !releaseSigningReady) {
    throw org.gradle.api.GradleException(
        "Release signing configuration is incomplete; all four RUQICLASS_RELEASE_* values are required."
    )
}
if (releaseTaskRequested && releaseSigningReady && !file(releaseStoreFile).isFile) {
    throw org.gradle.api.GradleException("Release signing store file does not exist.")
}
if (releaseTaskRequested && !releaseSigningReady && !experimentalDebugSigning) {
    throw org.gradle.api.GradleException(
        "Release signing is not configured. Supply the four RUQICLASS_RELEASE_* " +
            "environment variables, or explicitly set " +
            "RUQICLASS_EXPERIMENTAL_DEBUG_SIGNING=1 for a non-trial build."
    )
}

android {
    buildFeatures { aidl = true }
    sourceSets.getByName("main").java.srcDir(aiPayloadDirectory)
    namespace = "app.ruqiclass.carp"
    // Keep using the SDK/NDK already present on this machine.
    compileSdk = 35
    ndkVersion = "26.1.10909125"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.ruqiclass.carp"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 35
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (releaseSigningReady) {
        signingConfigs.create("userRelease") {
            storeFile = file(releaseStoreFile)
            storePassword = releaseStorePassword
            keyAlias = releaseKeyAlias
            keyPassword = releaseKeyPassword
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (releaseSigningReady) {
                signingConfig = signingConfigs.getByName("userRelease")
            } else if (experimentalDebugSigning) {
                signingConfig = signingConfigs.getByName("debug")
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

// Fixed, locally cached Apache-2.0 library. Used only by the opt-in Xiaomi adapter.
dependencies {
    implementation(files("libs/hiddenapibypass-6.1.aar"))
    // Official MIT client SDK, pinned with hashes in artifacts/island_281.
    implementation(files("libs/shizuku-api-13.1.5.aar", "libs/shizuku-provider-13.1.5.aar",
        "libs/shizuku-aidl-13.1.5.aar", "libs/shizuku-shared-13.1.5.aar"))
}
