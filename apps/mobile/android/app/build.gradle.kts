import java.net.URI
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val appId = providers.gradleProperty("icardApplicationId").orElse("com.example.icard").get()
val icardDefines = providers.gradleProperty("dart-defines").orElse("").get()
    .split(",").filter { it.isNotBlank() }
    .mapNotNull { value -> runCatching {
        String(Base64.getDecoder().decode(value), Charsets.UTF_8).split("=", limit = 2)
    }.getOrNull()?.takeIf { it.size == 2 } }
    .associate { it[0] to it[1] }
val icardHost = runCatching {
    URI(icardDefines["ICARD_PROFILE_ORIGIN"] ?: "").host
}.getOrNull() ?: "icard.example"
val releaseKeys = listOf("sideload", "play").associateWith { channel ->
    val properties = Properties()
    val keyFile = rootProject.file("key.$channel.properties")
    if (keyFile.isFile) keyFile.inputStream().use { properties.load(it) }
    properties
}

android {
    namespace = "com.example.icard"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = appId
        minSdk = 31
        targetSdk = 36
        manifestPlaceholders["profileHost"] = icardHost
        manifestPlaceholders["mapsKey"] = icardDefines["ICARD_GOOGLE_MAPS_KEY"].orEmpty()
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        releaseKeys.forEach { (channel, keys) ->
            create(channel) {
                storeFile = keys.getProperty("storeFile")?.let { rootProject.file(it) }
                storePassword = keys.getProperty("storePassword")
                keyAlias = keys.getProperty("keyAlias")
                keyPassword = keys.getProperty("keyPassword")
            }
        }
    }

    flavorDimensions += listOf("environment", "distribution")
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "I-card Dev"
        }
        create("prod") {
            dimension = "environment"
            manifestPlaceholders["appLabel"] = "I-card"
        }
        create("sideload") {
            dimension = "distribution"
            signingConfig = signingConfigs.getByName("sideload")
        }
        create("play") {
            dimension = "distribution"
            signingConfig = signingConfigs.getByName("play")
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        val channel = variant.productFlavors.single { it.first == "distribution" }.second
        val environment = variant.productFlavors.single { it.first == "environment" }.second
        val keys = releaseKeys.getValue(channel)
        val taskSuffix = variant.name.replaceFirstChar { it.uppercaseChar() }
        val checkSigning = tasks.register("check${taskSuffix}SigningInputs") {
            doLast {
                check(environment != "prod" || appId != "com.example.icard") {
                    "Đặt icardApplicationId trong android/gradle.properties trước khi ký prod."
                }
                check(listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
                    .all { !keys.getProperty(it).isNullOrBlank() }) {
                    "Thiếu thông tin ký trong android/key.$channel.properties."
                }
            }
        }
        tasks.matching { it.name == "pre${taskSuffix}Build" }.configureEach {
            dependsOn(checkSigning)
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
