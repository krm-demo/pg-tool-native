plugins {
    java
    id("org.graalvm.buildtools.native") version "1.1.20"
}

// The native binary of a released pg-tool: only the jars that Maven Central serves for it, plus the native-image
// setup of this repository (src/main). See README.md.
//   ./gradlew nativeCompile -Ppg-tool.release=21.103.1

// the released version of pg-tool on Maven Central: -Ppg-tool.release=21.103.1
val release = providers.gradleProperty("pg-tool.release")
    .orElse(provider { throw GradleException("which release of pg-tool? -Ppg-tool.release=<version>") })

dependencies {
    // pg-tool and all its dependencies (db-tool, core-utils, pgjdbc ...), as Maven Central serves them
    implementation(release.map { "io.github.krm-demo:pg-tool:$it" })
}

// the jars of the binary, to compare pg-tool-<version>.jar with Maven Central (build.yml)
tasks.register<Sync>("centralJarsCopy") {
    description = "Copies pg-tool <pg-tool.release> and its dependencies from Maven Central into build/central-jars"
    from(configurations.runtimeClasspath)
    into(layout.buildDirectory.dir("central-jars"))
}

graalvmNative {
    toolchainDetection = false
    // pgjdbc keeps its native-image metadata in the GraalVM Reachability Metadata repository, not in its jar
    metadataRepository {
        enabled = true
    }
    binaries.named("main") {
        imageName = "pg-tool"
        mainClass = "org.krmdemo.pgtool.PgTool"
        sharedLibrary = false
        // the binary runs on every CPU of its architecture, not only on CPUs like the one of the build
        buildArgs.add("-march=compatibility")
        // the commands: picocli-codegen wrote their configuration into the jar of db-tool;
        // what the tracing agent saw: src/main/resources/META-INF/native-image (scripts/collect-metadata.sh)
    }
}
