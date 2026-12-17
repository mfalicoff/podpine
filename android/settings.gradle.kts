pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")

// Gradle 9 will not configure a project in a read-only directory, and a
// Flutter SDK installed through Nix keeps plugins it ships, such as
// integration_test (a dev dependency), in the read-only store. Build those
// from a writable copy under build/, made once per SDK.
for (project in rootProject.children) {
    val androidDir = project.projectDir
    if (!androidDir.isDirectory || androidDir.canWrite()) continue
    val packageDir = androidDir.parentFile
    val copy = file(
        "../build/writable-plugins/${packageDir.name}-" +
            Integer.toHexString(packageDir.canonicalPath.hashCode()),
    )
    if (!copy.isDirectory) {
        val staging = File(copy.path + ".tmp")
        staging.deleteRecursively()
        packageDir.copyRecursively(staging)
        staging.renameTo(copy)
    }
    project.projectDir = File(copy, androidDir.name)
}
