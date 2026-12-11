## `nch --config` (`settings.nim`).

import std/[options, os, strutils, unittest]
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/settings
from nimchoo/registry import allAccess, allFragments, extensions, schema
import ./support/[rooms, styles, testglobals]

suite "nch --config: the settings":
  let dir = getTempDir() / "nch-test-introspect"

  test "the settings in force, with where each came from":
    let g = testGlobals(dir / "x.db", user = "bob")
    let text =
      configLines(g, 120, @["activities", "packages", "thirdcommand"]).plainText
    check "version" in text and "(--db; not made yet)" in text
    check "bob (there is no database yet)" in text and
      "not used (`--no-network`)" in text
    check "access" in text and "enforced" in text
    check "NCH_DB" in text and "thirdcommand" in text # (the commands are the ones given)
    check "there is no database yet" in text
    check "NO_COLOR" in text and "not set (default)" in text
      # (the environment, with its defaults)

  test "the database's path and where it came from are decided in one place":
    check dbPathAndSource(some("x.db")) == (path: "x.db", source: dsOption)
    check dbPathAndSource(none(string)).source in {dsEnvironment, dsDefault}
    check dbPathAndSource(none(string)).path == resolveDbPath(none(string))
    if dbPathAndSource(none(string)).source == dsDefault:
      check dbPathAndSource(none(string)).path == defaultDbPath()
  test "the fragments of the database are compared with the program's":
    removeDir dir
    createDir dir
    let path = dir / "y.db"
    openSession(path, allFragments, access = allAccess, extensions = extensions).close()
    check fragmentLines(path) ==
      @[
        "the schema has " & $schema.len &
          " fragments; the database contains all (checksums ok; no others)"
      ]
    # a fragment the database has and this program does not
    let s = openStore(path, allFragments, access = allAccess)
    s.db.execScript(
      "insert into fragment(name, applied_epoch, sha256) values ('zzz/001.sql', 0, 'x')"
    )
    s.db.execScript(
      "update fragment set sha256 = 'other' where name = 'user/001-schema.sql'"
    )
    s.close()
    let lines = fragmentLines(path).join("\n")
    check "zzz/001.sql: is present but unexpected" in lines
    check "user/001-schema.sql: is present but modified" in lines
    check lines.startsWith("the schema has " & $schema.len & " fragments")
    removeDir dir
