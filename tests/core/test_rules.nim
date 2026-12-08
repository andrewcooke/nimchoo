## Rules of CLAUDE.md that a scan of the source can check (F5 of the fifth review): every module opens with its `##`
## documentation and pushes `raises: []` after its imports, and no module has mutable state of its own outside the places
## the rules name.  A new exception is added here, with the reason, and to CLAUDE.md.

import std/[os, strutils, unittest]
import ../support/sources

const
  generated = ["src/nimchoo/registry.nim"]
    ## (written by `nimble registry`, documented by it)
  withoutPush = [
    "src/nimchoo/pkg/resource/web/workers.nim", # (async code is not `raises: []`)
    "src/nimchoo/pkg/library/childasync/childasync.nim", # (the same)
    "src/nimchoo/pkg/spine/importer/cmdname.nim", # (constants only)
  ]
  withState = [
    "src/nimchoo/pkg/library/profiling/profiling.nim", # (the timings, by phase)
    "src/nimchoo/pkg/resource/db/checkpointer.nim", # (the stop flag, an atomic)
    "src/nimchoo/pkg/spine/importer/pool.nim",
      # (the channels of the workers: Nim's `Channel` must be global)
    "src/nimchoo/pkg/resource/db/access.nim",
      # (the authorizer's thread variables, which SQLite's callback reads)
  ]

suite "the rules every module keeps":
  test "it opens with its documentation, a `##` comment":
    for s in sources("src"):
      if s.path notin generated:
        checkpoint s.path
        check s.text.startsWith("##")
  test "it pushes `raises: []`, so a proc raises only what it says (but the documented exceptions)":
    for s in sources("src"):
      if s.path notin generated and s.path notin withoutPush and
          not s.path.endsWith("/package.nim"):
        checkpoint s.path
        check "{.push raises: [].}" in s.text
  test "no mutable state of its own, but where the rules say":
    for s in sources("src"):
      if s.path notin withState:
        for line in s.text.splitLines:
          if line.startsWith("var ") or line == "var":
            checkpoint s.path & ": " & line
            check false
  test "no id is put in text a person reads: ids are internal (the author, 2026-12-08)":
    func idsShown(line: string): seq[string] =
      ## The `{...}` of a `fmt` or `~` text on the line that hold an id (not its count, nor what a call makes of it).
      for quote in ["fmt\"", "~\""]:
        var at = line.find(quote)
        while at >= 0:
          let ends = line.find('"', at + quote.len)
          let text = line[at + quote.len ..< (if ends < 0: line.len else: ends)]
          var open = text.find('{')
          while open >= 0:
            let close = text.find('}', open)
            if close < 0:
              break
            let inside = text[open + 1 ..< close]
            var word = ""
            for c in inside & " ":
              if c in IdentChars:
                word.add c
              else:
                if (
                  word in ["id", "ids"] or word.endsWith("Id") or word.endsWith("Ids")
                ) and ".len" notin inside and '(' notin inside:
                  result.add inside
                word = ""
            open = text.find('{', close)
          at = (if ends < 0: -1 else: line.find(quote, ends + 1))

    check idsShown("""x = fmt"climb {id} and {n}"""") == @["id"]
    check idsShown("""~"{ids.len} rides of {userName} {a.activityId}"""") ==
      @["a.activityId"]
    check idsShown("""fmt"{shownName(st, id)}"""").len == 0
    for s in sources("src"):
      for n, line in pairs(s.text.splitLines):
        for shown in idsShown(line):
          checkpoint s.path & ":" & $(n + 1) & ": {" & shown & "}"
          check false
  test "a test's `Globals` with a database is made by `testGlobals`, so it is offline (F2)":
    var found = 0
    for s in sources("tests"):
      if s.path.endsWith("support/testglobals.nim") or
          s.path.endsWith("core/test_rules.nim"):
        continue
      var at = s.text.find("Globals(")
      while at >= 0:
        # (the construction, to its closing bracket)
        var depth = 0
        var k = at + "Globals".len
        while k < s.text.len:
          if s.text[k] == '(':
            inc depth
          elif s.text[k] == ')':
            dec depth
            if depth == 0:
              break
          inc k
        let body = s.text[at .. min(k, s.text.high)]
        checkpoint s.path & ": " & body.splitWhitespace.join(" ")
        check "dbPath" notin body
        inc found
        at = s.text.find("Globals(", at + 1)
    check found > 0 # (the scan sees the ones there are)

suite "the tests mirror the source (F5)":
  test "every directory of tests is one of the source's, and every package has tests":
    var testDirs: seq[string]
    for s in sources("tests"):
      let name = s.path.extractFilename
      let d = s.path.parentDir # ("tests/activities")
      if name.startsWith("test_") and not d.startsWith("tests/support") and
          not d.startsWith("tests/tools") and d notin testDirs:
        testDirs.add d
    for d in testDirs:
      let rel = d[min(d.len, "tests/".len) .. ^1]
      checkpoint d
      check d == "tests" or dirExists(repository / "src/nimchoo/pkg" / rel) or
        dirExists(repository / "src/nimchoo" / rel)
    for s in sources("src/nimchoo/pkg"):
      if s.path.extractFilename == "package.nim":
        let rel = s.path.parentDir["src/nimchoo/pkg/".len .. ^1]
        checkpoint "tests/" & rel
        check ("tests/" & rel) in testDirs
