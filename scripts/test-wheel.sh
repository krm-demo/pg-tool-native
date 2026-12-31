#!/usr/bin/env bash
# The checks of one system before publishing on PyPI: pip install krm-demo-pg-tool from the wheels as users do (pip picks the
# wheel of this system), the binary of the wheel found by pg_tool, its version, what it refuses; with CU_PG_URL,
# CU_PG_USER and CU_PG_PASSWORD also queries through pg_tool.query and pg_tool.save on that PostgreSQL.
#   scripts/test-wheel.sh <version> <dir with the wheels>
# The Python is $PYTHON (default: python).
set -euo pipefail
VERSION=$1; WHEELS=$(cd "$2" && pwd)
export VERSION
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
"${PYTHON:-python}" -m venv "$work/venv"
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) PY=$work/venv/Scripts/python.exe ;; *) PY=$work/venv/bin/python ;; esac

echo "== pip install krm-demo-pg-tool==$VERSION"
"$PY" -m pip install --quiet --disable-pip-version-check --no-index --find-links "$WHEELS" "krm-demo-pg-tool==$VERSION"
"$PY" -m pip show krm-demo-pg-tool | sed -n 1,3p   # sed reads it all: no broken pipe

echo "== the binary of the wheel, found by pg_tool"
"$PY" - <<'PY'
import os, sysconfig, tempfile
import pg_tool as pg
binary = pg.find_binary()
print("find_binary:", binary)
same = os.path.normcase(os.path.dirname(binary)) == os.path.normcase(sysconfig.get_path("scripts"))
assert same, "not the binary of the wheel"
first = pg.run("--version").stdout.splitlines()[0]
print(first)
assert first == f"pg-tool {os.environ['VERSION']}", first
assert pg.__version__ == os.environ["VERSION"], pg.__version__
try:
    pg.query("select 1", url="jdbc:h2:mem:")
    raise AssertionError("pg-tool took jdbc:h2:")
except pg.PgToolError as e:
    assert e.returncode == 2 and "use db-tool" in str(e), (e.returncode, str(e))
try:
    pg.query("select 1", url="jdbc:postgresql://127.0.0.1:1/none", timeout=3, password="not-printed")
    raise AssertionError("a query without a server")
except pg.PgToolError as e:
    assert e.returncode == 1 and "hint: " in e.stderr, e.stderr
    assert "not-printed" not in e.stderr
print("refusals: ok")

if os.environ.get("CU_PG_URL"):
    c = dict(url=os.environ["CU_PG_URL"], user=os.environ["CU_PG_USER"], password=os.environ["CU_PG_PASSWORD"])
    pg.query("drop table if exists cu_pg_wheel", write=True, **c)
    pg.query("create table cu_pg_wheel (id int, name text, at timestamptz, doc jsonb, tags int[])", write=True, **c)
    pg.query("insert into cu_pg_wheel values (1, 'бета', '2026-12-31 06:00+00', '{\"k\": 1}', '{1,NULL}')", write=True, **c)
    rows = pg.query("select * from cu_pg_wheel", **c)
    print(rows)
    assert rows == [{"id": 1, "name": "бета", "at": "2026-12-31T06:00:00Z", "doc": '{"k": 1}', "tags": [1, None]}], rows
    with tempfile.TemporaryDirectory() as d:
        for ext in ("html", "svg", "png", "gif"):
            path = pg.save("select * from cu_pg_wheel", os.path.join(d, "t." + ext), **c)
            assert os.path.getsize(path) > 0, path
    pg.query("drop table cu_pg_wheel", write=True, **c)
    print("queries on PostgreSQL: ok")
PY
"$PY" -m pg_tool --version | head -1
echo "== passed: pg-tool $VERSION on $(uname -s) $(uname -m)"
