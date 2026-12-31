#!/usr/bin/env bash
# Records what pg-tool reaches by reflection, resources and proxies, with the tracing agent of GraalVM, into
#   src/main/resources/META-INF/native-image/io.github.krm-demo/pg-tool-agent/reachability-metadata.json
# It runs pg-tool on the JVM through every format and the usual errors against a real PostgreSQL. Run it after a
# release of pg-tool that uses a new library or a new part of one (the binary fails with
# MissingReflectionRegistrationError, or with a NullPointerException where the JVM has none):
#   GRAALVM_HOME=/path/to/graalvm-25 \
#   CU_PG_URL=jdbc:postgresql://localhost:5432/postgres CU_PG_USER=postgres CU_PG_PASSWORD=... \
#     scripts/collect-metadata.sh 21.103.1
# It clones krm-demo/core-utils at that tag into core-utils/ (ignored by git); CORE_UTILS=<dir> uses a checkout of
# yours as it is (the version then only names the output).
set -euo pipefail
: "${GRAALVM_HOME:?GRAALVM_HOME must point to GraalVM 25}"
: "${CU_PG_URL:?CU_PG_URL: a PostgreSQL to run the queries on, jdbc:postgresql://host:port/database}"
: "${CU_PG_USER:?CU_PG_USER: its user}"
: "${CU_PG_PASSWORD:?CU_PG_PASSWORD: the password of that user}"
VERSION=${1:?which release of pg-tool? scripts/collect-metadata.sh <version>}
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/src/main/resources/META-INF/native-image/io.github.krm-demo/pg-tool-agent/reachability-metadata.json"
cu="${CORE_UTILS:-$root/core-utils}"
runs="$cu/pg-tool/build/native-image-agent"
tmp="$cu/pg-tool/build/agent-out"
if [ -z "${CORE_UTILS:-}" ]; then
  [ -d "$cu/.git" ] || git clone -q https://github.com/krm-demo/core-utils.git "$cu"
  git -C "$cu" fetch -q --tags
  git -C "$cu" checkout -q "$VERSION"
fi
rm -rf "$runs" "$tmp"
mkdir -p "$tmp" "$(dirname "$out")"
(cd "$cu" && ./gradlew --no-watch-fs -q :pg-tool:installDist)
bin="$cu/pg-tool/build/install/pg-tool/bin/pg-tool"

# the launcher of installDist runs on JAVA_HOME with PG_TOOL_OPTS: one directory of metadata per run of pg-tool
export JAVA_HOME="$GRAALVM_HOME"
export PG_TOOL_OPTS="-agentlib:native-image-agent=config-output-dir=$runs/run-{pid}-{datetime}"
export DB_TOOL_URL="$CU_PG_URL" DB_TOOL_USER="$CU_PG_USER" DB_TOOL_PASSWORD="$CU_PG_PASSWORD"
pg() { "$bin" "$@" > /dev/null 2>&1 || true; }

pg --help
pg --version
pg query --help
pg query
pg query --url jdbc:h2:mem: "select 1"
pg query --driver-jar x.jar "select 1"
pg query --url jdbc:postgresql://127.0.0.1:1/none --timeout 3 "select 1"
pg query --password-env NO_SUCH_VARIABLE "select 1"
pg query --write "drop table if exists cu_pg_agent"
pg query --write "create table cu_pg_agent (id int primary key, name text, price numeric(8, 2), born date,
  at timestamptz, t timestamp, tm time, tags text[], doc jsonb, j json, u uuid, ok boolean, b bytea, iv interval,
  ip inet, r real, d double precision, big bigint)"
pg query --write "insert into cu_pg_agent values
  (1, 'alpha', 9.50, '2026-01-02', '2026-12-31 06:00+00', '2026-12-31 06:00', '06:00', '{a,b}', '{\"k\": 1}', '[1]',
   'a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11', true, '\\xdeadbeef', '1 day 2 hours', '10.0.0.1', 1.5, 2.25, 9007199254740993),
  (2, 'бета 😀', null, null, null, null, null, '{x,NULL}', '[]', null, null, false, null, null, null, null, null, null)"
sql="select * from cu_pg_agent order by id"
for f in table json yaml html svg; do pg query --format "$f" "$sql"; done
for f in table json yaml html svg; do pg query --color always --format "$f" "$sql"; done
for ext in html svg png gif json yaml txt; do pg query -o "$tmp/out.$ext" "$sql"; done
pg query -o "$tmp/sorted.svg" --order-by price:desc --order-by name --title "agent" --page-rows 1 --seconds 1 "$sql"
pg query -o "$tmp/sorted.gif" --order-by price:desc --page-rows 1 "$sql"
pg query --max-rows 1 "$sql"
echo "select version()" | "$bin" query --format yaml - > /dev/null 2>&1 || true
pg query "show server_version"
pg query "explain select * from cu_pg_agent where id = 1"
pg query "with r as (select generate_series(1, 30) g) select g, g * g sq from r"
pg query "select * from pg_stat_activity"
pg query "delete from cu_pg_agent"
pg query "select * from no_such_table"
pg query --timeout 1 "select pg_sleep(3)"
DB_TOOL_PASSWORD=wrong "$bin" query "select 1" > /dev/null 2>&1 || true
pg query --write "drop table cu_pg_agent"

python3 "$root/scripts/merge-metadata.py" "$runs"/*/reachability-metadata.json > "$out"
echo "$(ls "$runs" | wc -l | tr -d ' ') runs of pg-tool $VERSION -> $out"
git -C "$root" diff --stat -- "$out" || true
