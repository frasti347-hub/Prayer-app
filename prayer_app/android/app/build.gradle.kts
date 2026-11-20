import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing reads the upload key from android/key.properties, which Git
// ignores. A release build without it stops instead of signing with the debug
// key, so no debug-signed release APK can be handed out by mistake.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val requiredKeyProperties = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
val missingKeyProperties = requiredKeyProperties.filter { keyProperties.getProperty(it).isNullOrBlank() }

android {
    namespace = "app.praymate"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.praymate"
        if (providers.gradleProperty("target").orNull?.replace('\\', '/')
                ?.endsWith("integration_test/navigation_performance_test.dart") == true) {
            applicationIdSuffix = ".navigation_benchmark"
        }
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
        testInstrumentationRunner = "app.praymate.alarm.AlarmInstrumentation"
    }

    signingConfigs {
        if (missingKeyProperties.isEmpty()) {
            create("upload") {
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload")
        }
    }
}

// A release build without the .env values ships an app whose sign-in only
// says "coming soon" and where nobody can sign in. Stop the build instead.
// Flutter passes each --dart-define as base64 "KEY=VALUE" in this property.
val requiredDartDefines = listOf("SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "GOOGLE_WEB_CLIENT_ID")
val dartDefines = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(',').filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .associate { it.substringBefore('=') to it.substringAfter('=', "") }
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        val missing = requiredDartDefines.filter { dartDefines[it].isNullOrBlank() }
        if (missing.isNotEmpty()) throw GradleException(
            "Release builds need ${missing.joinToString()}. " +
                "Build with --dart-define-from-file=.env (see .env.example).")
        if (missingKeyProperties.isNotEmpty()) throw GradleException(
            "Release builds need the upload key. Add ${missingKeyProperties.joinToString()} " +
                "to android/key.properties.")
        val storeFile = file(keyProperties.getProperty("storeFile"))
        if (!storeFile.isFile) throw GradleException(
            "The upload keystore in android/key.properties does not exist: ${storeFile.path}")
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
