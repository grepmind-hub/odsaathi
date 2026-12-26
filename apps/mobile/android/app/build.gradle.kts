plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase is enabled only when the matching flavor has its own configuration.
tasks.configureEach {
    val flavor = listOf("Development", "Production").firstOrNull {
        name.startsWith("process" + it) || name.startsWith("pre" + it)
    }
    if (flavor != null && !file("src/" + flavor.lowercase() + "/google-services.json").isFile) {
        if (name.endsWith("GoogleServices")) {
            enabled = false
        }
        if (name.startsWith("pre") && name.endsWith("Build")) {
            doFirst {
                val generated = layout.buildDirectory.dir("generated/res").get().asFile
                val stale = generated.listFiles()?.any {
                    it.name.startsWith("process" + flavor) &&
                        it.name.endsWith("GoogleServices") &&
                        it.walkTopDown().any { resource -> resource.isFile }
                } == true
                check(!stale) {
                    "Stale " + flavor + " Firebase resources exist without matching configuration; clean the build."
                }
            }
        }
    }
}

android {
    namespace = "com.odsaathi.app"
    // sms_autofill 2.6.1 compiles against API 37. This changes the compile
    // API only; targetSdk, signing, and the Flutter/Android SDK paths stay intact.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.odsaathi.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = (project.findProperty("GOOGLE_MAPS_API_KEY") as String?) ?: System.getenv("GOOGLE_MAPS_API_KEY") ?: ""
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("development") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
        }
        create("production") {
            dimension = "environment"
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
