# pg-tool-native

[pg-tool docs](https://github.com/krm-demo/core-utils/tree/main/pg-tool#readme) · [core-utils](https://github.com/krm-demo/core-utils) · **pg-tool-native** · [th-tool-native](https://github.com/krm-demo/th-tool-native)

Native binaries of [pg-tool](https://github.com/krm-demo/core-utils/tree/main/pg-tool) for Linux, macOS and Windows:
one file, no Java, made by [GraalVM native-image](https://www.graalvm.org/latest/reference-manual/native-image/) from
each release of `io.github.krm-demo:pg-tool` on Maven Central. pg-tool runs SQL on PostgreSQL and the databases that
speak its protocol (CockroachDB, YugabyteDB, Aurora and RDS for PostgreSQL, AlloyDB, Neon, Supabase, Timescale) and
shows the result as a table in the console, JSON, YAML, an HTML page, SVG, PNG or GIF. Read-only unless `--write`.

| `pg-tool query "select 1"` on an M-series Mac, local PostgreSQL | Time |
|---|---|
| on the JVM (JDK 25) | ~345 ms |
| native binary | ~53 ms |

For any other JDBC database: [db-tool](https://github.com/krm-demo/core-utils/tree/main/db-tool) on the JVM
(`jbang db-tool@krm-demo/core-utils`), the same commands with any driver. A native binary cannot load drivers at run
time, which is why pg-tool exists.

## Install

| System | Install |
|---|---|
| any Linux or macOS | `curl -fsSL https://raw.githubusercontent.com/krm-demo/pg-tool-native/main/install.sh \| sh` |
| Windows | `pg-tool-<version>-windows-x64.zip` from the [releases](https://github.com/krm-demo/pg-tool-native/releases) |
| any system with Java 21+ | `jbang pg-tool@krm-demo/core-utils` (the same tool on the JVM) |

[install.sh](install.sh) puts `pg-tool` into `~/.local/bin` (another directory: `PG_TOOL_BIN=/usr/local/bin`, an
exact version: `sh -s -- 21.103.1`), checks the SHA-256 of the download and tells you if that directory is not on your
`PATH` yet. Every [release](https://github.com/krm-demo/pg-tool-native/releases) has the archives to unpack by hand:
`pg-tool-<version>-<linux|macos>-<x64|arm64>.tar.gz` and `pg-tool-<version>-windows-x64.zip`, with their checksums.
Linux binaries need glibc 2.34 or newer (RHEL 9, Ubuntu 22.04, Debian 12 and newer).

```console
$ export DB_TOOL_URL=jdbc:postgresql://localhost:5432/app DB_TOOL_USER=app
$ read -rs DB_TOOL_PASSWORD && export DB_TOOL_PASSWORD
$ pg-tool query "select datname, numbackends from pg_stat_database where datname is not null"
$ pg-tool query -o activity.html "select * from pg_stat_activity"
```

Python and Node.js, with the binary inside: `pip install krm-demo-pg-tool` ([pypi.yml](.github/workflows/pypi.yml)) and
`npm install @krm-demo/pg-tool` ([npm.yml](.github/workflows/npm.yml)), both from the releases here, tested on the five
systems (on Linux against PostgreSQL 17) before they are published, by trusted publishing (no tokens). Homebrew,
Scoop, apt and dnf come later.

## How a release gets here

```
core-utils release-public ──▶ Maven Central ──▶ poll.yml here (every 30 minutes) ──▶ build.yml ──▶ GitHub release
```

1. [poll.yml](.github/workflows/poll.yml) runs every 30 minutes and reads
   [maven-metadata.xml](https://repo1.maven.org/maven2/io/github/krm-demo/pg-tool/maven-metadata.xml) of pg-tool. When
   the newest version has no release here yet and its jar, POM and module download, it calls build.yml.
2. [build.yml](.github/workflows/build.yml) builds the binary on each of the five systems from the jars Maven Central
   serves, checks it with [scripts/check-binary.sh](scripts/check-binary.sh) (help, refusals, no server; on Linux also
   every type and format against PostgreSQL 17), and makes a draft release.
3. The release becomes public when the `pg-tool-<version>.jar` on Maven Central is the jar every binary was built from.

A pull request here builds and checks the binaries from the `main` branch of core-utils and releases nothing.

## Build it yourself

```bash
export JAVA_HOME=/path/to/graalvm-25
./gradlew nativeCompile -Ppg-tool.release=21.103.1
scripts/check-binary.sh build/native/nativeCompile/pg-tool
```

The native-image setup: the commands are registered by picocli-codegen inside the jar of db-tool; pgjdbc comes with
its metadata from the [GraalVM Reachability Metadata](https://github.com/oracle/graalvm-reachability-metadata)
repository; the rest was recorded by the GraalVM tracing agent ([scripts/collect-metadata.sh](scripts/collect-metadata.sh))
into `src/main/resources/META-INF/native-image`.
