import com.android.build.api.artifact.SingleArtifact
import javax.xml.parsers.DocumentBuilderFactory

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

// Public app identifiers are supplied by protected release configuration. No
// production publisher or ad unit is invented in source code.
val googleSampleAdMobAppId = "ca-app-pub-3940256099942544~3347511713"
val productionAdMobAppId = providers.environmentVariable("P4U_ADMOB_ANDROID_APP_ID").orNull ?: googleSampleAdMobAppId
val approvedAdMobAppId = providers.environmentVariable("P4U_ADMOB_ANDROID_APPROVED_APP_ID").orNull
val productionAdMobApproved = Regex("^ca-app-pub-[0-9]{16}~[0-9]{10}$").matches(productionAdMobAppId) &&
    !productionAdMobAppId.startsWith("ca-app-pub-3940256099942544") &&
    approvedAdMobAppId == productionAdMobAppId

android {
    namespace = "net.planext4u.customer"
    buildFeatures {
        buildConfig = true
        resValues = true
    }
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "net.planext4u.customer"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["admobAppId"] = googleSampleAdMobAppId
        manifestPlaceholders["admobProductionApproved"] = "false"
    }

    flavorDimensions += "environment"
    productFlavors {
        create("development") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Planext4u Customer Dev")
            manifestPlaceholders["deepLinkHost"] = "dev.planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-customer-dev"
            manifestPlaceholders["deepLinkPathPrefix"] = "/app"
            manifestPlaceholders["usesCleartextTraffic"] = "true"
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            resValue("string", "app_name", "Planext4u Customer Staging")
            manifestPlaceholders["deepLinkHost"] = "staging.planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-customer-staging"
            manifestPlaceholders["deepLinkPathPrefix"] = "/app"
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
        create("production") {
            dimension = "environment"
            manifestPlaceholders["admobAppId"] = productionAdMobAppId
            manifestPlaceholders["admobProductionApproved"] = productionAdMobApproved.toString()
            resValue("string", "app_name", "Planext4u Customer")
            manifestPlaceholders["deepLinkHost"] = "planext4u.net"
            manifestPlaceholders["deepLinkScheme"] = "planext4u-customer"
            manifestPlaceholders["deepLinkPathPrefix"] = "/app"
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
            proguardFiles("proguard-rules.pro")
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
    if (productionReleaseRequested && !productionAdMobApproved) {
        throw GradleException("Production advertising requires an approved native AdMob app ID from protected CI; Google sample IDs cannot ship.")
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

dependencies {
    constraints {
        // Flutter3.41 integration_test exposes legacy Espresso3.2 as API.
        // Pin the current stable test runtime with unique AGP9 namespaces;
        // do not disable manifest validation or remove instrumentation support.
        implementation("androidx.test.espresso:espresso-core:3.7.0")
        implementation("androidx.test.espresso:espresso-idling-resource:3.7.0")
    }
    // Paystack's Pusher/WebSocket dependency exposes SLF4J 1.7 without a binder.
    // Supply its explicit no-op backend so R8 sees the real class and native
    // payment-library logs retain SLF4J's default no-op behavior.
    runtimeOnly("org.slf4j:slf4j-nop:1.7.36")
}

// Verify the actual merged artifact, including all SDK manifests, before any
// application package can be assembled. INTERNET/network and UMP remain intact.
val contextualAdForbiddenPermissions = setOf(
    "com.google.android.gms.permission.AD_ID",
    "android.permission.ACCESS_ADSERVICES_AD_ID",
    "android.permission.ACCESS_ADSERVICES_ATTRIBUTION",
    "android.permission.ACCESS_ADSERVICES_TOPICS",
)
androidComponents.onVariants { variant ->
    val variantName = variant.name.replaceFirstChar { it.uppercase() }
    val mergedManifest = variant.artifacts.get(SingleArtifact.MERGED_MANIFEST)
    val validation = tasks.register("verify${variantName}ContextualAdManifest") {
        inputs.file(mergedManifest)
        doLast {
            val factory = DocumentBuilderFactory.newInstance().apply {
                isNamespaceAware = true
                setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
                setFeature("http://xml.org/sax/features/external-general-entities", false)
                setFeature("http://xml.org/sax/features/external-parameter-entities", false)
            }
            val document = factory.newDocumentBuilder().parse(mergedManifest.get().asFile)
            val declared = listOf("uses-permission", "uses-permission-sdk-23").flatMap { tag ->
                val nodes = document.getElementsByTagName(tag)
                (0 until nodes.length).mapNotNull {
                    nodes.item(it).attributes.getNamedItemNS(
                        "http://schemas.android.com/apk/res/android", "name",
                    )?.nodeValue
                }
            }.toSet()
            val forbidden = declared.intersect(contextualAdForbiddenPermissions)
            if (forbidden.isNotEmpty()) {
                throw GradleException("Contextual banner manifest contains forbidden advertising permissions: ${forbidden.sorted().joinToString()}")
            }
            if (!declared.containsAll(setOf("android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE"))) {
                throw GradleException("Contextual banner manifest is missing required network permissions.")
            }
        }
    }
    tasks.matching { it.name == "assemble$variantName" || it.name == "bundle$variantName" || it.name == "package$variantName" }
        .configureEach { dependsOn(validation) }
}
