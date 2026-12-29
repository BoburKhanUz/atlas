import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Read only from the command line's -P properties: gradle.properties, ~/.gradle
// and ORG_GRADLE_PROJECT_* environment variables can NOT let the debug key sign a
// release build, so it cannot be switched on by accident or left on in a shared
// config (the signing guard below).
val allowDebugSigning = gradle.startParameter.projectProperties["allowDebugSigning"] == "true"

android {
    namespace = "uz.lookly.app"
    // 37, above targetSdk: flutter_local_notifications 23 (the morning reminder,
    // ADR 0014) is built against it.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (the morning reminder, ADR 0014) uses
        // java.time on Android versions that lack it.
        isCoreLibraryDesugaringEnabled = true
    }

    // BuildConfig.VERSION_NAME and VERSION_CODE go into crash records (CrashRecords.kt).
    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        applicationId = "uz.lookly.app"
        // Written out, not Flutter's defaults: a Flutter upgrade must not change
        // which phones can install the app, or the behaviour Android gives it.
        // Google Play takes new apps and updates only with targetSdk 36 or higher
        // (since 2026-08-31; docs/release/android-release.md).
        minSdk = 24
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Store signing: android/key.properties (never committed, git-ignored)
    // with storeFile, storePassword, keyAlias and keyPassword; on GitHub
    // tool/release/build_aab.sh writes it for the one build and removes it. A
    // release build WITHOUT it fails — see the signing guard below. The only
    // escape hatch is an explicit command-line `-PallowDebugSigning=true` (with
    // `flutter build`: `-PallowDebugSigning=true` / `--android-project-arg`),
    // which signs an APK with the debug key for the team's own test phones. Such
    // builds must never be distributed; an App Bundle, which is only for Google
    // Play, can not be made that way.
    val keystoreProperties = Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    val hasReleaseKey = keystoreProperties.getProperty("storeFile") != null

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // An app of its own on the phone ("Lookly (debug)", src/debug), next to
            // the store's: neither replaces the other or reads its data.
            applicationIdSuffix = ".debug"
        }
        release {
            // Without a key there is no signing at all, never the debug key by
            // default; the guard below fails such a build before it starts.
            signingConfig = when {
                hasReleaseKey -> signingConfigs.getByName("release")
                allowDebugSigning -> signingConfigs.getByName("debug")
                else -> null
            }
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}

// Release signing guard (fails closed).
val releaseBundleTasks = setOf("bundleRelease", "packageReleaseBundle", "signReleaseBundle")

gradle.taskGraph.whenReady {
    val names = allTasks.filter { it.project == project }.map { it.name }
    val releaseBundleRequested = names.any { it in releaseBundleTasks }
    val releaseTaskRequested = releaseBundleRequested || names.any { name ->
        name.endsWith("Release") && listOf("assemble", "bundle", "package", "sign").any { name.startsWith(it) }
    }
    if (!releaseTaskRequested) return@whenReady

    val keyProps = Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    if (keyProps.isEmpty) {
        if (!allowDebugSigning) {
            throw GradleException(
                "Release signing is not configured: android/key.properties is missing. " +
                    "Create it (see apps/mobile/config/README.md, 'Android release signing'). " +
                    "For a LOCAL, NON-DISTRIBUTABLE test APK only, pass -PallowDebugSigning=true on the command line."
            )
        }
        if (releaseBundleRequested) {
            throw GradleException(
                "An App Bundle is only for Google Play and needs the release key: " +
                    "-PallowDebugSigning=true is for test APKs (flutter build apk)."
            )
        }
        // quiet: shown even with -q, which `flutter build` uses.
        logger.quiet("WARNING: release build signed with the DEBUG key (-PallowDebugSigning=true). Do NOT distribute it.")
        return@whenReady
    }
    val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword").filter { keyProps.getProperty(it).isNullOrBlank() }
    if (missing.isNotEmpty()) {
        throw GradleException("android/key.properties is incomplete; missing: ${missing.joinToString()}")
    }
    val storeFile = project.file(keyProps.getProperty("storeFile"))
    if (!storeFile.isFile) {
        throw GradleException("android/key.properties storeFile does not exist: ${keyProps.getProperty("storeFile")}")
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
    // On-device subject segmentation (SubjectCutout.kt): the photo never
    // leaves the phone. Google Play services downloads the model at install
    // time (AndroidManifest meta-data); until then the original photo is used.
    implementation("com.google.android.gms:play-services-mlkit-subject-segmentation:16.0.0-beta1")
    // Library desugaring for flutter_local_notifications (ADR 0014).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
