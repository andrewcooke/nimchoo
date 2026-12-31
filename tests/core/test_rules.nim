## Rules of CLAUDE.md that a scan of the source can check: every module opens with its `##` documentation and pushes
## `raises: []` after its imports, and no module has mutable state of its own outside the places the rules name.  A new
## exception is added here, with the reason.

import std/[os, strutils, unittest]
from std/unicode import runeLen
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
  test "a comment is wrapped at 120 columns (nph leaves it as it is), but for a table or a command, which is indented":
    for dir in ["src", "tests", "tools"]:
      for s in sources(dir):
        if s.path notin generated:
          for line in s.text.splitLines:
            let indented = "#     " in line
            if line.strip.startsWith("#") and line.runeLen > 120 and not indented:
              checkpoint s.path & ": " & line
              check false
  test "a script opens with a comment, and its comments are wrapped at 120 columns too":
    for dir in ["src", "tests", "tools"]:
      for s in sources(dir, [".nim", ".js"]):
        if s.path.endsWith(".js"):
          checkpoint s.path
          check s.text.startsWith("//")
          for line in s.text.splitLines:
            if line.strip.startsWith("//") and line.runeLen > 120:
              checkpoint line
              check false
  test "the page of a template has no script of its own but the object it is given and what it includes":
    for s in sources("src", [".html"]):
      var inside = false
      for line in s.text.splitLines:
        if "</script>" in line:
          inside = false
        elif inside:
          checkpoint s.path & ": " & line
          check line.startsWith("const page = {{{")
        elif line == "<script>":
          inside = true
  test "the source has no program among it: every file has an extension (a module compiled where it stands has none)":
    for path in walkDirRec(repository / "src", relative = true):
      checkpoint path
      check path.splitFile.ext.len > 0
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
  test "no id is put in text a person reads: ids are internal":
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
  test "a test's `Globals` with a database is made by `testGlobals`, so it is offline":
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

suite "the tests mirror the source":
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

func notStandingAlone(line: string): seq[string] =
  ## What on a line of source refers to something a comment cannot rely on: a note in `dev/` but the designs that
  ## stay (`dev/PACKAGES.md`, `dev/DATABASE.md`), the short-term `TODO`, a review, or a decision dated by its author.
  var at = line.find("dev/")
  while at >= 0:
    var k = at + "dev/".len
    while k < line.len and line[k] in IdentChars + {'-'}:
      inc k
    let name = line[at ..< k]
    if (at == 0 or line[at - 1] notin {'/'} + IdentChars) and
        line.continuesWith(".md", k) and name notin ["dev/PACKAGES", "dev/DATABASE"]:
      result.add name & ".md"
    at = line.find("dev/", k)
  if "TODO" in line:
    result.add "TODO"
  for ordinal in [
    "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth"
  ]:
    if (ordinal & " review") in line:
      result.add ordinal & " review"
  if "review-" in line:
    result.add "review-"
  for dated in ["the author, 20", "with the author 20", "decided 20"]:
    if dated in line:
      result.add dated

const largeTypes = ["Profile", "Folded"]
  ## types too large to copy at every call of a routine: a whole FIT profile, a whole text laid out

func copiedByNesting(text: string): seq[string] =
  ## The nested procs that use a large parameter of the routine they are in, as `routine/nested: parameter`: a closure
  ## keeps a copy of each parameter it uses, made at every call of the routine.
  func words(s: string): seq[string] =
    s.split(AllChars - IdentChars)

  func indent(s: string): int =
    s.len - s.strip(trailing = false).len

  func routine(s: string): string =
    ## The name of the proc or func that starts on the line ("": none does).
    let w = s.strip.words
    if w.len > 1 and w[0] in ["proc", "func"]:
      w[1]
    else:
      ""

  let lines = text.splitLines
  var
    outer = ""
    large: seq[string] # its large parameters
    nested = ""
    depth = 0 # the indent of the nested proc
    signature = false # still in the outer one's
  for line in lines:
    if line.strip.len == 0:
      continue
    if line.indent == 0 and not line.startsWith(")"):
      outer = line.routine
      large = @[]
      nested = ""
      signature = outer.len > 0
    if signature:
      for t in largeTypes:
        for part in line.split({',', ';', '(', ')'}):
          let named = part.split(':')
          if named.len == 2 and named[1].strip == t:
            large.add named[0].strip
      signature = not line.endsWith("=")
      continue
    if nested.len > 0 and line.indent <= depth:
      nested = ""
    if nested.len == 0 and line.routine.len > 0:
      nested = line.routine
      depth = line.indent
    if nested.len > 0:
      for p in large:
        let found = outer & "/" & nested & ": " & p
        if p in line.words and found notin result:
          result.add found

suite "large parameters are not copied":
  test "no nested proc uses a large parameter of the routine it is in":
    check copiedByNesting(
      """
proc textValue(p: Profile, r: Record): string =
  func shown(n: int): int =
    n

  proc element(i: int): string =
    valueName(p, i)

  element(shown(1)) & name(p)
"""
    ) == @["textValue/element: p"]
    check copiedByNesting(
      """
func holdOf(
    t: Laid, shown: Folded
): int =
  func last(s: int): int =
    shown.lines.len - s

  last(1)

func other(shown: int): int =
  func last(s: int): int =
    shown - s

  last(1)
"""
    ) == @["holdOf/last: shown"]
    for s in sources("src"):
      for found in copiedByNesting(s.text):
        checkpoint s.path & ": " & found
        check false

suite "comments stand alone":
  test "no line of the source refers to a note, a review or a dated decision":
    check notStandingAlone(
      "## the rules (dev/PACKAGES.md, \"Imports\"; dev/DATABASE.md)"
    ).len == 0
    check notStandingAlone("sh -c 'x 2>/dev/null'").len == 0
    check notStandingAlone("## the design (dev/terrain.md, decision 3)") ==
      @["dev/terrain.md"]
    check notStandingAlone("# (B3 of the fifth review; TODO item 2)") ==
      @["TODO", "fifth review"]
    check notStandingAlone("## (the author, 2026-11-30: lighter)") == @[
      "the author, 20"
    ]
    for dir in ["src", "tests", "tools"]:
      for s in sources(dir, [".nim", ".js"]):
        # (not the fragments: a database refuses one whose text has changed, so they change only at a squash)
        if s.path.endsWith("core/test_rules.nim"):
          continue
        for n, line in pairs(s.text.splitLines):
          for found in notStandingAlone(line):
            checkpoint s.path & ":" & $(n + 1) & ": " & found
            check false
