#!/usr/bin/env bash
# The checks of one system before publishing on npm: npm install @krm-demo/pg-tool from the packages as users do (the
# main package and the one of this system), the binary of that package found by pg-tool, its version, what it
# refuses; with CU_PG_URL, CU_PG_USER and CU_PG_PASSWORD also queries through query() and save() on that PostgreSQL.
#   scripts/test-package.sh <version> <target, like macos-arm64> <dir with the .tgz packages>
set -euo pipefail
VERSION=$1; TARGET=$2; PACKAGES=$(cd "$3" && pwd)
export VERSION TARGET
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir "$work/project" && cd "$work/project"

echo "== npm install @krm-demo/pg-tool@$VERSION"
echo '{ "private": true, "type": "module" }' > package.json
npm install --no-audit --no-fund "$PACKAGES/krm-demo-pg-tool-$VERSION.tgz" "$PACKAGES/krm-demo-pg-tool-$TARGET-$VERSION.tgz"
npm ls --all

echo "== the binary of the package of this system, found by pg-tool"
cat > check.mjs <<'JS'
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import * as pg from "@krm-demo/pg-tool";
const binary = pg.findBinary();
console.log("findBinary:", binary);
const expected = path.join("node_modules", "@krm-demo", `pg-tool-${process.env.TARGET}`, "bin");
if (!path.dirname(binary).endsWith(expected)) throw new Error(`not the binary of the package: ${binary}`);
const first = pg.run(["--version"]).stdout.split(/\r?\n/)[0];
console.log(first);
if (first !== `pg-tool ${process.env.VERSION}`) throw new Error(first);
const refused = (f, test) => { try { f(); } catch (e) { if (test(e)) return; throw e; } throw new Error("not refused"); };
refused(() => pg.query("select 1", { url: "jdbc:h2:mem:" }), (e) => e.exitCode === 2 && e.message.includes("use db-tool"));
refused(() => pg.query("select 1", { url: "jdbc:postgresql://127.0.0.1:1/none", timeout: 3, password: "not-printed" }),
  (e) => e.exitCode === 1 && e.stderr.includes("hint: ") && !e.stderr.includes("not-printed"));
console.log("refusals: ok");
if (process.env.CU_PG_URL) {
  const c = { url: process.env.CU_PG_URL, user: process.env.CU_PG_USER, password: process.env.CU_PG_PASSWORD };
  pg.query("drop table if exists cu_pg_npm", { ...c, write: true });
  pg.query("create table cu_pg_npm (id int, name text, at timestamptz, doc jsonb, tags int[])", { ...c, write: true });
  pg.query(`insert into cu_pg_npm values (1, 'бета', '2026-12-31 06:00+00', '{"k": 1}', '{1,NULL}')`, { ...c, write: true });
  const rows = pg.query("select * from cu_pg_npm", c);
  console.log(JSON.stringify(rows));
  const want = [{ id: 1, name: "бета", at: "2026-12-31T06:00:00Z", doc: '{"k": 1}', tags: [1, null] }];
  if (JSON.stringify(rows) !== JSON.stringify(want)) throw new Error("rows");
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "pg-npm-"));
  for (const ext of ["html", "svg", "png", "gif"]) {
    const file = pg.save("select * from cu_pg_npm", path.join(dir, `t.${ext}`), c);
    if (!(fs.statSync(file).size > 0)) throw new Error(file);
  }
  pg.query("drop table cu_pg_npm", { ...c, write: true });
  console.log("queries on PostgreSQL: ok");
}
JS
node check.mjs
npx --no-install pg-tool --version | head -1
echo "== passed: pg-tool $VERSION ($TARGET) on $(uname -s) $(uname -m)"
