import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.zion.app"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Specify unique Application ID matching Firebase console
        applicationId = "com.zion.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // Signing: the workflow decodes the official keystore into
            // android/key.properties when the ANDROID_KEYSTORE_* secrets exist,
            // and this block uses it. When they do not exist, we fall back to
            // the debug key so a release *build* is still possible — the point
            // being that "release" means optimised, minified and small, which is
            // what people install; it does not mean "signed by the church".
            //
            // A debug-key release cannot be published to Play Store and cannot
            // upgrade over an official build, but it installs and runs. That is
            // strictly better than shipping a 200 MB debug APK while waiting for
            // a keystore.
            val keystoreFile = rootProject.file("key.properties")
            if (keystoreFile.exists()) {
                val keystoreProperties = Properties()
                keystoreFile.inputStream().use { stream ->
                    keystoreProperties.load(stream)
                }
                signingConfigs.create("release") {
                    storeFile = file(keystoreProperties.getProperty("storeFile"))
                    storePassword = keystoreProperties.getProperty("storePassword")
                    keyAlias = keystoreProperties.getProperty("keyAlias")
                    keyPassword = keystoreProperties.getProperty("keyPassword")
                }
                signingConfig = signingConfigs.getByName("release")
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }

            // Shrinking: R8 removes unreachable code and renames everything it
            // can. Flutter's own Dart code is already tree-shaken by the
            // compiler, so the win here is on the Android/Java side and on
            // resources. Rule files live in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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
