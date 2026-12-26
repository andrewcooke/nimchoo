## The script of what was given by hand (src/nimchoo/pkg/resource/db/given.nim): its lines, and what changes them.

import std/[options, os, strutils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/pkg/resource/db/given
import ../../support/testglobals

let dir = getTempDir() / "nch-test-given"
removeDir(dir)
createDir(dir)

proc fresh(name: string): string =
  dir / name & ".db"

proc commands(db: string): seq[string] =
  for l in readFile(scriptPath(db)).splitLines:
    if l.startsWith("nch "):
      result.add l

suite "the script of settings":
  test "words are read as a shell reads them":
    check wordsOf("nch a 'b c' \"d e\" f\\ g ''") ==
      some(@["nch", "a", "b c", "d e", "f g", ""])
    check wordsOf("'it'\"'\"'s' x'y'z") == some(@["it's", "xyz"])
    check wordsOf("a 'b").isNone and wordsOf("a \\").isNone
  test "what is written is read back the same, whatever is in it":
    let db = fresh("round")
    let g = testGlobals(db)
    let words = @["landmarks", "--add", "The Tree's \"hill\" $HOME \\ `x`", "", "a*b"]
    g.keep(db, words)
    check commandsOf(db) == @[words]
  test "a line is known by its first words: given again it is changed where it is":
    let db = fresh("keep")
    let g = testGlobals(db)
    g.keep(db, @["users", "--edit", "a", "--fthr"], @["150bpm"])
    g.keep(db, @["landmarks", "--add", "b"], @["--at", "-33.1,-70.2"])
    g.keep(db, @["users", "--edit", "a", "--fthr"], @["160bpm"])
    g.keep(db, @["users", "--edit", "x", "--rename"], @["a"], first = true)
    check commands(db) ==
      @[
        "nch users --edit x --rename a", "nch users --edit a --fthr 160bpm",
        "nch landmarks --add b --at -33.1,-70.2",
      ]
    g.forget(db, @["users", "--edit", "a", "--fthr"])
    check commandsOf(db).len == 2
  test "a line that says a list grows and shrinks, and goes when it says nothing":
    let db = fresh("list")
    let g = testGlobals(db)
    let key = @["tags", "--add", "x", "--starts"]
    g.keepAmong(db, key, add = @["1", "2"], drop = @[])
    g.keepAmong(db, key, add = @["2", "3"], drop = @["1"])
    check commands(db) == @["nch tags --add x --starts 2 3"]
    check g.keeps(db, key, "3") and not g.keeps(db, key, "1")
    g.keepAmong(db, key, add = @[], drop = @["2", "3"])
    check commandsOf(db).len == 0
  test "what a person writes in it stays: comments, and a line that is no command":
    let db = fresh("comments")
    writeFile(scriptPath(db), "#!/bin/sh\n# mine\nnch a b\n\necho nch\n")
    let g = testGlobals(db)
    g.keep(db, @["a"], @["c"])
    g.keep(db, @["d"])
    check readFile(scriptPath(db)) == "#!/bin/sh\n# mine\nnch a c\n\necho nch\nnch d\n"
  test "the script does not change while it is run, nor is there one for a database in memory":
    let db = fresh("repeating")
    var g = testGlobals(db)
    g.repeating = Repeating()
    g.keep(db, @["a"])
    check not fileExists(scriptPath(db))
    g.show(osOut, plain("said")) # (kept, not written)
    check g.repeating.said.len == 1
    testGlobals(":memory:").keep(":memory:", @["a"])
    check not fileExists(scriptPath(":memory:"))
