## The exported symbols that nothing outside their module uses (tools/unused.nim): its parts, and the whole on a small
## program (tests/data/unused/) with a symbol for each case.

import std/[options, os, sequtils, strutils, unittest]
import ../../tools/unused

suite "tools: what nimsuggest says":
  test "a def, a use and an outline line are read; anything else is not":
    let a = parseAnswer(
      "use\tskProc\tlib.localOnly\tproc (): int\t/p/src/lib.nim\t30\t2\t\"\"\t100"
    )
    check a.isSome and a.get.kind == "use" and a.get.name == "lib.localOnly" and
      a.get.file == "/p/src/lib.nim" and a.get.line == 30 and a.get.col == 2
    check parseAnswer("usage: sug|con|def|use").isNone
    check parseAnswer("def\tskProc\tx\t\tf\tnot a number\t1\t\"\"\t100").isNone
  test "the bare name of a symbol, an operator's too":
    check bareName("steps.someStep") == "someStep"
    check bareName("ids.`$`") == "$"
    check bareName("sqltext.`&`") == "&"
  test "operators and the procs Nim calls by name are implicit":
    check isImplicit("$") and isImplicit("==") and isImplicit("hash") and
      isImplicit("items")
    check not isImplicit("someStep")

suite "tools: reading the source":
  test "a declaration is exported when its name is followed by a star":
    check isExported("func someStep*(n: int): Line =", 5, "someStep")
    check isExported("func `$`*(t: Tag): string =", 5, "$")
    check not isExported("func someStep(n: int): Line =", 5, "someStep")
    check not isExported("func other*(n: int): Line =", 5, "someStep")
  test "comments are blanked out, strings are kept (a name in a string may be code)":
    let code = codeOf(
      "let a = b # c\n## d\necho fmt\"{e}\" # f\nlet g = '#' & \"#\" & h\n#[ i\nj ]# k\nlet l = r\"\\\" # m\nlet n = \"\\\" # o\""
    )
    check code[0].identifiers == @["let", "a", "b"]
    check code[1].strip == ""
    check "e" in code[2].identifiers and "f" notin code[2].identifiers
    check "h" in code[3].identifiers
    check code[4].strip == "" and code[5].identifiers == @["k"]
    check "m" notin code[6].identifiers
      # (a raw string has no escapes: it ends before the #)
    check "o" in code[7].identifiers # (an escaped quote does not end a string)
  test "a long string runs over lines, and a # in it is not a comment":
    let code = codeOf("let s = \"\"\"\n# not a comment: n\n\"\"\" # o")
    check "n" in code[1].identifiers and "o" notin code[2].identifiers
  test "identifiers are compared as Nim compares names":
    check identifiers("foo_Bar(fooBar)") == @["foobar", "foobar"]
  test "a declaration with {.used.} is seen, on its first line or a later one":
    check hasUsedPragma(@["proc a*() {.used.} =", "  discard"], 1)
    check hasUsedPragma(
      @["proc a*(", "    x: int", ") {.raises: [], used.} =", "  discard"], 1
    )
    check not hasUsedPragma(@["proc a*() =", "  b() {.used.}"], 1)
  test "a template's body is the lines indented under it":
    check bodyEnd(@["template t*() =", "  a()", "", "  b()", "proc c() ="], 1) == 4

suite "tools: the verdict":
  test "a use is in its own file, a test or elsewhere; one with no file cannot be placed":
    check placeOf("/p/src/a.nim", "/p/src/a.nim", "/p/tests") == plOwn
    check placeOf("/p/tests/t.nim", "/p/src/a.nim", "/p/tests") == plTests
    check placeOf("/p/src/b.nim", "/p/src/a.nim", "/p/tests") == plElsewhere
    check placeOf("", "/p/src/a.nim", "/p/tests") == plElsewhere
  test "the places decide; its own module and its tests together are not reported":
    check verdictOf({}, false) == vUnused
    check verdictOf({plOwn}, false) == vLocal
    check verdictOf({plTests}, false) == vTestsOnly
    check verdictOf({plOwn, plTests}, false) == vUsed
    check verdictOf({plOwn, plElsewhere}, false) == vUsed
  test "nothing found is said":
    check report(@[], "/p") == @["nothing to report"]
  test "a type is reported only when nothing uses it":
    check verdictOf({}, true) == vUnused
    check verdictOf({plOwn}, true) == vUsed and verdictOf({plTests}, true) == vUsed

suite "tools: the whole, on a small program":
  test "each symbol is judged as its name says":
    if findExe("nimsuggest") == "":
      skip()
    else:
      let project = currentSourcePath.parentDir.parentDir / "data" / "unused"
      let work = getTempDir() / "nch-test-unused"
      let found = findUnused(
        mains = @[project / "main.nim", project / "tests" / "check.nim"],
        sources = @[project / "src" / "lib.nim"],
        scanned = @[project / "main.nim", project / "tests" / "check.nim"],
        tests = project / "tests",
        work = work,
        jobs = 2,
      )
      removeDir(work)
      proc verdict(name: string): Verdict =
        let s = found.filterIt(it.name == name)
        doAssert s.len == 1, name
        s[0].verdict

      check found.allIt(it.answered)
      check verdict("unusedProc") == vUnused and verdict("unusedConst") == vUnused
      check verdict("UnusedType") == vUnused
      check verdict("onlyInAComment") == vUnused
      check verdict("localOnly") == vLocal
      check verdict("testsOnly") == vTestsOnly
      check verdict("inTemplate") == vLocal and
        found.filterIt(it.name == "inTemplate")[0].inTemplate
      for name in [
        "localAndTests", "usedByMain", "throughFmt", "usedInGeneric", "Colour",
        "callIt", "generic", "noop",
      ]:
        checkpoint name
        check verdict(name) == vUsed
      check found.allIt(it.name != "markedUsed")
      check found.filterIt(it.name == "$")[0].implicit
      let lines = report(found, project)
      check lines[0] == "unused (delete it): 4"
      check lines.anyIt(
        it.startsWith("  src/lib.nim:") and it.endsWith("  proc unusedProc")
      )
