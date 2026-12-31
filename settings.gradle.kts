// The native binary of a released pg-tool: only the jars that Maven Central serves for it, plus the native-image
// setup of this repository (src/main). See README.md.
//   ./gradlew nativeCompile -Ppg-tool.release=21.37.1
pluginManagement {
    repositories {
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        // -Ppg-tool.repo=<dir>: the release bundle of core-utils unzipped (a Maven repository with the same jars that
        // Maven Central gets), read instead of Central for io.github.krm-demo; everything else comes from Central
        providers.gradleProperty("pg-tool.repo").orNull?.let { dir ->
            exclusiveContent {
                forRepository { maven { name = "coreUtilsBundle"; url = settingsDir.resolve(dir).toURI() } }
                filter { includeGroup("io.github.krm-demo") }
            }
        }
        mavenCentral()
    }
}

rootProject.name = "pg-tool-native"
