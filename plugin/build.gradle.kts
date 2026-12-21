plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

// ---------------------------------------------------------------------------
// Single source of truth for versions. The .gdap file declares
// the same Maven coordinates in the .gdap so Godot adds them to the game's Gradle
// build; `syncGdap` substitutes them when packaging.
// ---------------------------------------------------------------------------
val pluginName = "HopsicleAdMob"
val pluginPackageName = "com.hyperlane.hopsicle.admob"
val godotVersion = "4.7.2.stable"
val playServicesAdsVersion = "25.5.0"
val umpVersion = "4.0.0"
val firebaseCrashlyticsVersion = "20.0.6"
val firebaseAnalyticsVersion = "24.0.0"

android {
    namespace = pluginPackageName
    compileSdk = 36

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        minSdk = 24
        manifestPlaceholders["godotPluginName"] = pluginName
        manifestPlaceholders["godotPluginPackageName"] = pluginPackageName
        buildConfigField("String", "GODOT_PLUGIN_NAME", "\"$pluginName\"")
        setProperty("archivesBaseName", pluginName)
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    // Provided by the Godot app at runtime: never bundle it.
    compileOnly("org.godotengine:godot:$godotVersion")

    // compileOnly as well: AARs do not carry transitive dependencies, so the
    // `.gdap` lists these into the game's Gradle build instead.
    compileOnly("com.google.android.gms:play-services-ads:$playServicesAdsVersion")
    compileOnly("com.google.android.ump:user-messaging-platform:$umpVersion")
    compileOnly("com.google.firebase:firebase-crashlytics:$firebaseCrashlyticsVersion")
    compileOnly("com.google.firebase:firebase-analytics:$firebaseAnalyticsVersion")
}

// ---------------------------------------------------------------------------
// Packaging: builds dist/addons/ and dist/android/plugins/ ready to copy into a Godot project.
// ---------------------------------------------------------------------------
val addonDir = rootProject.layout.projectDirectory.dir("dist/addons/$pluginName")

val androidPluginsDir = rootProject.layout.projectDirectory.dir("dist/android/plugins")

// One AAR serves debug and release exports: the .gdap names a single binary.
val copyAARToAndroidPlugins by tasks.registering(Copy::class) {
    description = "Copies the release AAR into dist/android/plugins"
    from("build/outputs/aar")
    include("$pluginName-release.aar")
    rename { "$pluginName.aar" }
    into(androidPluginsDir)
}

val tokens = mapOf(
    "PLUGIN_NAME" to pluginName,
    "PLAY_SERVICES_ADS_VERSION" to playServicesAdsVersion,
    "UMP_VERSION" to umpVersion,
    "FIREBASE_CRASHLYTICS_VERSION" to firebaseCrashlyticsVersion,
    "FIREBASE_ANALYTICS_VERSION" to firebaseAnalyticsVersion,
)

fun Copy.fillTokens(pattern: String) {
    inputs.properties(tokens)
    filesMatching(pattern) {
        filter { line -> tokens.entries.fold(line) { acc, (k, v) -> acc.replace("@$k@", v) } }
    }
}

val syncExportScripts by tasks.registering(Copy::class) {
    description = "Copies the editor/export scripts into the addon folder"
    from("export_scripts_template")
    into(addonDir)
    fillTokens("**/*.gd")
}

val syncGdap by tasks.registering(Copy::class) {
    description = "Writes the .gdap file next to the AAR, filling in versions"
    from("gdap_template")
    into(androidPluginsDir)
    fillTokens("**/*.gdap")
}

tasks.named("assemble").configure {
    finalizedBy(copyAARToAndroidPlugins, syncExportScripts, syncGdap)
}

tasks.named<Delete>("clean").configure {
    delete(addonDir, androidPluginsDir)
}
