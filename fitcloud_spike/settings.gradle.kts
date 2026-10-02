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
        // Repositori SDK FitCloud. Sengaja HTTP tanpa TLS — itu memang
        // alamat resmi yang diberikan vendor, jadi allowInsecureProtocol wajib.
        maven {
            url = uri("http://120.78.153.20:8081/repository/maven-public/")
            isAllowInsecureProtocol = true
        }
    }
}

rootProject.name = "fitcloud_spike"
include(":app")
