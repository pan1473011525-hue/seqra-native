import java.util.Locale
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val seqraVersionName = "1.5.1"
val signingPropertiesFile = rootProject.file("signing.properties")
val signingProperties = Properties().apply {
    require(signingPropertiesFile.isFile) {
        "Missing local release signing configuration: ${signingPropertiesFile.absolutePath}"
    }
    signingPropertiesFile.inputStream().use(::load)
}

android {
    namespace = "com.seqra.mobile"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.seqra.mobile"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = seqraVersionName
    }

    signingConfigs {
        create("release") {
            storeFile = file(signingProperties.getProperty("storeFile"))
            storePassword = signingProperties.getProperty("storePassword")
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("release")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

val installPackageDir = rootProject.projectDir.parentFile.resolve("安装包")

androidComponents {
    onVariants { variant ->
        val capitalizedName = variant.name.replaceFirstChar {
            if (it.isLowerCase()) it.titlecase(Locale.ROOT) else it.toString()
        }
        val copyTask = tasks.register<Copy>("copy${capitalizedName}ApkToInstallers") {
            from(layout.buildDirectory.file("outputs/apk/${variant.name}/app-${variant.name}.apk"))
            into(installPackageDir)
            rename {
                "Seqra-${seqraVersionName}-android-${variant.name}.apk"
            }
        }

        tasks.matching { it.name == "assemble$capitalizedName" }.configureEach {
            finalizedBy(copyTask)
        }
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")

    implementation(composeBom)
    androidTestImplementation(composeBom)

    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.datastore:datastore-preferences:1.1.1")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.navigation:navigation-compose:2.8.5")
    implementation("androidx.camera:camera-camera2:1.4.2")
    implementation("androidx.camera:camera-lifecycle:1.4.2")
    implementation("androidx.camera:camera-view:1.4.2")
    implementation("com.google.mlkit:barcode-scanning:17.3.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    debugImplementation("androidx.compose.ui:ui-tooling")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
