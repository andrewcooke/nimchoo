import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[globals, line]
import ../support/sources

suite "globals: nothing writes to the terminal behind the theme's back":
  test "only the low-level writers and the output for programs use stdout and stderr themselves":
    # (everything a person reads goes through `g.show`, so that it is in the theme)
    let allowed = [
      "core/globals.nim", # (`say` itself)
      "completion.nim", # (the completion script and the words offered: for the shell)
      "ui/live.nim", # (the live display: its lines are drawn in the theme)
      "child/detached.nim", # (written out before the process is copied)
      "ui/screen.nim", # (a page over the screen: its lines are drawn in the theme)
      "library/zip/zipchild.nim", # (a child process's report to its parent)
      "importer/batch.nim", # (the profiling report, for developers)
      "fit/command.nim", # (its CSV, for programs, as it is)
    ]
    var found: seq[string]
    for s in sources("src"):
      let path = s.path
      if allowed.anyIt(path.endsWith(it)):
        continue
      for n, line in s.text.splitLines.toSeq:
        let code = line.strip
        if code.startsWith("#"):
          continue
        if "stdout.say" in code or "stderr.say" in code or "stdout.write" in code or
            "stderr.write" in code or code.startsWith("echo "):
          found.add path & ":" & $(n + 1)
    check found.len == 0
    if found.len > 0:
      echo found.join("\n")

suite "globals: messages on one line":
  test "the lines of a message from below are joined, blank ones left out":
    check oneLine("Permission denied\nAdditional info: /x/\n") ==
      "Permission denied; Additional info: /x/"
    check oneLine("one line") == "one line"

suite "globals: warnings and what was done":
  test "each has its prefix and its style, on one line":
    check warnLine("a\nb").text == "warning: a; b" and
      $warnLine("x")[0].styles[0] == "warn"
    check doneLine(@[span("3", "select"), span(" of 5")]).text == "done: 3 of 5"

  test "a message from a Line is all in its style, its literal text keeps the backticks":
    let m = warnLine(@[span("use "), span("nch log", "code")])
    check m.text == "warning: use nch log"
    check m.plainText == "warning: use `nch log`"
    check m.allIt(($it.styles[0]) == "warn")
    check m[^1].isCode
    check warnLine(@[span("in "), span("/a\nb", "code")]).text == "warning: in /a; b"

  test "no fmt\"...\" holds a \\n: it is a raw string, so that is a backslash and an n, not a newline":
    var found: seq[string]
    for s in sources("src"):
      let path = s.path
      for i, whole in s.text.splitLines.toSeq:
        let l = whole.split("##")[0]
        var at = l.find("fmt\"")
        while at >= 0:
          let close = l.find('"', at + 4)
          if close > 0 and "\\n" in l[at + 4 ..< close]:
            found.add path & ":" & $(i + 1)
          at = l.find("fmt\"", at + 4)
    check found.len == 0
    for f in found:
      checkpoint f

  test "no other code writes the prefixes by hand: they come from warnLine and doneLine":
    var found: seq[string]
    for s in sources("src"):
      let path = s.path
      if path.endsWith("core/globals.nim") or path.endsWith("registry.nim"):
        continue
      for i, whole in s.text.splitLines.toSeq:
        let l = whole.split("##")[0] # (a comment may quote an example)
        for prefix in [
          "\"note: ", "\"warning: ", "\"done: ", "fmt\"note: ", "fmt\"warning: ",
          "fmt\"done: ",
        ]:
          if prefix in l:
            found.add path & ":" & $(i + 1)
    check found.len == 0
    if found.len > 0:
      echo "prefixes written by hand: ", found.join(", ")

suite "globals: the width of a window":
  test "g.width says how wide text may be; with none, a pipe's":
    var g = Globals()
    check g.textWidth(osOut) == pipedWidth and g.textWidth(osErr) == pipedWidth
    g.width = [some(100), some(60)]
    check g.textWidth(osOut) == 100 and g.textWidth(osErr) == 60
  test "only `nch` asks the terminal: a command takes the width from its Globals":
    var found: seq[string]
    for s in sources("src/nimchoo/pkg"):
      if s.path.endsWith("command.nim") and "helpWidth(" in s.text:
        found.add s.path
    check found.len == 0
