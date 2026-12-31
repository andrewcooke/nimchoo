## `nch --config` (`settings.nim`).

import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/settings
from nimchoo/registry import allAccess, allFragments, extensions, schema
import ./support/[laid, rooms, sources, styles, testglobals]

suite "nch --config: the settings":
  let dir = getTempDir() / "nch-test-introspect"

  test "the settings in force, with where each came from":
    let g = testGlobals(dir / "x.db", user = "bob")
    let text = configOf(g, @["activities", "packages", "thirdcommand"])
      .laidOf(room(120)).whole.plainText
    check "version" in text and "(--db; not made yet)" in text
    check "bob (there is no database yet)" in text and "not used (--no-network)" in text
    check "access" in text and "enforced" in text
    check "NCH_DB" in text and "thirdcommand" in text # (the commands are the ones given)
    check "there is no database yet" in text
    check "NO_COLOR" in text and "not set (default)" in text
      # (the environment, with its defaults)

  test "every variable of the environment that the program reads by its name is there":
    let text =
      configOf(testGlobals(dir / "x.db"), @[]).laidOf(room(120)).whole.plainText
    var found = 0
    for s in sources("src"):
      for call in ["getEnv(\"", "existsEnv(\"", "envOpt(\""]:
        for part in s.text.split(call)[1 .. ^1]:
          let name = part[0 ..< part.find('"')]
          inc found
          checkpoint s.path & " reads " & name
          check name in text
    check found > 10

  test "in the window the settings are a table without headings, and the environment's headings stay":
    let g = testGlobals(dir / "x.db", user = "bob")
    let laid = configOf(g, @["activities"]).laidOf(room(80))
    check laid.linesOf.anyIt(span("--no-network", "code") in it.unshaded)
      # (offline, as tests are)
    check laid.heading[0].isNone and laid.heading[^1].isSome
    let first = laid.heading.find(laid.heading[^1])
      # (the environment's first line: its headings)
    check laid.linesOf[first].text.startsWith("variable")
    check laid.heading[0 ..< first].allIt(it.isNone)

  test "the database's path and where it came from are decided in one place":
    check dbPathAndSource(some("x.db")) ==
      (path: getCurrentDir() / "x.db", source: dsOption)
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
