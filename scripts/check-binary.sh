#!/usr/bin/env bash
# Checks a native binary of pg-tool. Without a database: --version, --help, the refusals (exit 2) and the hint when
# no server answers. With CU_PG_URL, CU_PG_USER, CU_PG_PASSWORD: queries of every type of value in every format on a
# real PostgreSQL, compared with what the JVM prints where JVM_PG_TOOL names the launcher of the same release.
#   scripts/check-binary.sh build/native/nativeCompile/pg-tool
set -uo pipefail
bin=${1:?the binary: scripts/check-binary.sh <pg-tool>}
out=$(mktemp -d)
fails=0
ok()   { echo "ok    $1"; }
fail() { echo "FAIL  $1"; fails=$((fails + 1)); }
expect() {   # expect <name> <exit code> <text in the output> -- <args>
  local name=$1 code=$2 text=$3; shift 4
  local got rc
  got=$("$bin" "$@" 2>&1); rc=$?
  got=$(sed $'s/\x1b\\[[0-9;]*m//g' <<< "$got")   # picocli colors the help in Git Bash on Windows even in a pipe
  if [ "$rc" = "$code" ] && grep -qF -- "$text" <<< "$got"; then ok "$name"; else fail "$name (exit $rc)"; echo "$got" | head -5; fi
}

expect "version"            0 "pg-tool "                       -- --version
expect "help"               0 "Usage: pg-tool"                 -- --help
expect "query help"         0 "The databases that speak the protocol of PostgreSQL" -- query --help
expect "no sql"             2 "See 'pg-tool query --help'"     -- query --url jdbc:postgresql://localhost/x
expect "another database"   2 "use db-tool"                    -- query --url jdbc:h2:mem: "select 1"
expect "no driver jars"     2 "takes no --driver-jar"          -- query --url jdbc:postgresql://localhost/x --driver-jar x.jar "select 1"
expect "no server"          1 "hint: "                         -- query --url jdbc:postgresql://127.0.0.1:1/none --timeout 3 "select 1"

if [ -n "${CU_PG_URL:-}" ]; then
  export DB_TOOL_URL="$CU_PG_URL" DB_TOOL_USER="${CU_PG_USER:-}" DB_TOOL_PASSWORD="${CU_PG_PASSWORD:-}"
  "$bin" query --write "drop table if exists cu_pg_native" > /dev/null 2>&1
  expect "create"           0 "updated"                        -- query --write "create table cu_pg_native (id int primary key,
    name text, price numeric(8, 2), born date, at timestamptz, tags text[], doc jsonb, u uuid, ok boolean, b bytea,
    iv interval, ip inet)"
  expect "insert"           0 "│       2 │"                    -- query --write "insert into cu_pg_native values
    (1, 'alpha', 9.50, '2026-01-02', '2026-12-31 06:00+00', '{a,b}', '{\"k\": 1}', 'a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11',
     true, '\\xdeadbeef', '1 day 2 hours', '10.0.0.1'),
    (2, 'бета 😀', null, null, null, '{x,NULL}', '[]', null, false, null, null, null)"
  expect "read only"        1 "only statements that read"      -- query "delete from cu_pg_native"
  expect "sql error"        1 "does not exist"                 -- query "select * from no_such_table"
  expect "wrong password"   1 "password"                       -- query --password-env NO_SUCH_VARIABLE_HERE "select 1"
  expect "timeout"          1 "--timeout"                      -- query --timeout 1 "select pg_sleep(3)"
  sql="select * from cu_pg_native order by id"
  expect "table"            0 "2026-12-31T06:00Z"              -- query "$sql"
  expect "json"             0 '"at": "2026-12-31T06:00:00Z"'   -- query --format json "$sql"
  expect "yaml"             0 "name: бета 😀"                  -- query --format yaml "$sql"
  for ext in html svg png gif json yaml txt; do
    expect "file .$ext"     0 "wrote "                         -- query -o "$out/t.$ext" "$sql"
  done
  expect "svg orders"       0 "wrote "                         -- query -o "$out/o.svg" --order-by price:desc --page-rows 1 "$sql"
  head -c 8 "$out/t.png" | od -An -c | grep -q "P   N   G" && ok "png signature" || fail "png signature"
  head -c 6 "$out/t.gif" | grep -q "GIF89a" && ok "gif signature" || fail "gif signature"
  if [ -n "${JVM_PG_TOOL:-}" ]; then
    for f in table json yaml html; do
      diff <("$JVM_PG_TOOL" query --color never --format "$f" "$sql" 2>&1 | sed -E 's/[0-9]+ ms/N ms/') \
           <("$bin" query --color never --format "$f" "$sql" 2>&1 | sed -E 's/[0-9]+ ms/N ms/') > "$out/diff-$f" \
        && ok "same $f as the JVM" || { fail "same $f as the JVM"; head -10 "$out/diff-$f"; }
    done
  fi
  "$bin" query --write "drop table cu_pg_native" > /dev/null 2>&1
fi
rm -rf "$out"
echo "$fails failed"
[ "$fails" = 0 ]
