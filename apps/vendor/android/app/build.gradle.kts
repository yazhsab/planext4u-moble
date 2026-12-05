import com.google.gms.googleservices.GoogleServicesPlugin.MissingGoogleServicesStrategy
import com.google.gms.googleservices.GoogleServicesTask

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") apply false
}

val protectedFirebaseConfigPresent =
    file("google-services.json").isFile ||
        listOf("development", "staging", "production").any {
            file("src/$it/google-services.json").isFile
        }
if (protectedFirebaseConfigPresent) {
    apply(plugin = "com.google.gms.google-services")
    // The local synthetic sign-in can run without a Firebase project.
    androidComponents.onVariants(
        androidComponents.selector().withFlavor("environment" to "development")
    ) { variant ->
        val taskVariant = variant.name.replaceFirstChar { it.uppercaseChar() }
        tasks.named<GoogleServicesTask>("process${taskVariant}GoogleServices") {
            missingGoogleServicesStrategy.set(MissingGoogleServicesStrategy.IGNORE)
        }
    }
}

val releaseKeystorePath = providers.environmentVariable("ANDROID_KEYSTORE_PATH").orNull
val releaseKeystorePassword = providers.environmentVariable("ANDROID_KEYSTORE_PASSWORD").orNull
val releaseKeyAlias = providers.environmentVariable("ANDROID_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("ANDROID_KEY_PASSWORD").orNull
val protectedAndroidSigningPresent = listOf(
    releaseKeystorePath,
    releaseKeystorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { !it.isNullOrBlank() } && file(releaseKeystorePath ?: "missing").isFile

android {
    namespace = "net.planext4u.vendor"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "net.planext4u.vendor"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("development") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Planext4u Vendor Dev")
            manifestPlaceholders["deepLinkHost"] = "dev.planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-vendor-dev"
            manifestPlaceholders["deepLinkPathPrefix"] = "/vendor"
            manifestPlaceholders["usesCleartextTraffic"] = "true"
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            resValue("string", "app_name", "Planext4u Vendor Staging")
            manifestPlaceholders["deepLinkHost"] = "staging.planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-vendor-staging"
            manifestPlaceholders["deepLinkPathPrefix"] = "/vendor"
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
        create("production") {
            dimension = "environment"
            resValue("string", "app_name", "Planext4u Vendor")
            manifestPlaceholders["deepLinkHost"] = "planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-vendor"
            manifestPlaceholders["deepLinkPathPrefix"] = "/vendor"
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
    }

    signingConfigs {
        if (protectedAndroidSigningPresent) {
            create("protectedRelease") {
                storeFile = file(releaseKeystorePath!!)
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            if (protectedAndroidSigningPresent) {
                signingConfig = signingConfigs.getByName("protectedRelease")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    // Flutter can add production compilation prerequisites to other flavors.
    // Require protected signing whenever a production distribution is produced.
    val productionDistributionTask =
        Regex("(?i)^(assemble|bundle|package|sign|install|publish)productionrelease.*")
    val productionReleaseRequested = allTasks.any {
        it.project == project && productionDistributionTask.matches(it.name)
    }
    if (productionReleaseRequested && !protectedAndroidSigningPresent) {
        throw GradleException(
            "Production release signing must be supplied by the protected CI environment.",
        )
    }
}

flutter {
    source = "../.."
}
