pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "filee-offline"

// engine: the deterministic engine (plan section 5.7). Plain Kotlin, no Android, so its tests run on any JVM.
// app: the Android app (Jetpack Compose).
include(":engine", ":app")
