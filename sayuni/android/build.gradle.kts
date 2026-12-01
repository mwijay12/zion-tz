allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// ─────────────────────────────────────────────────────────────────────────────
//  Plugin compileSdk floor
//
//  Several Android plugins this app depends on (audio_service and its
//  androidx.* transitive dependencies) are still published compiled against
//  android-33, while their own dependencies now require android-34+:
//
//    Dependency 'androidx.annotation:annotation-experimental:1.4.0' requires
//    libraries and applications that depend on it to compile against version
//    34 or later of the Android APIs. :audio_service is currently compiled
//    against android-33.
//
//  That is not something the app's own `compileSdk = 36` can fix — the check
//  is per module. Rather than pin the whole project to an old toolchain or wait
//  for third-party releases, raise the floor for the plugin modules only. The
//  app module keeps its own explicit compileSdk.
//
//  This is a build-configuration change with no runtime effect: it lets those
//  modules see the newer APIs, it does not opt the app into new behaviour
//  (that would be targetSdk).
// ─────────────────────────────────────────────────────────────────────────────
subprojects {
    afterEvaluate {
        extensions.findByName("android")?.let { android ->
            val getCompileSdk = android.javaClass.methods.firstOrNull {
                it.name == "getCompileSdkVersion" || it.name == "getCompileSdk"
            }
            val current = runCatching { getCompileSdk?.invoke(android) as? Int }.getOrNull()
            if (current != null && current < 34 && project.name != "app") {
                runCatching {
                    android.javaClass.methods.firstOrNull {
                        it.name == "setCompileSdkVersion" || it.name == "setCompileSdk"
                    }?.invoke(android, 34)
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
