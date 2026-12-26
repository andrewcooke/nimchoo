import std/[options, os, sequtils, strutils, times, unittest]
import nimchoo/core/logfile

let dir = getTempDir() / "nch-test-logfile"

proc fresh(name: string): string =
  result = dir / name
  removeDir(result)
  createDir(result)

proc fixed(): Time {.raises: [].} =
  fromUnix(1_793_000_000) # 2026-10-26T07:33:20Z

proc lines(path: string): seq[string] =
  readFile(path).splitLines.filterIt(it.len > 0)

suite "log: where it goes":
  test "NCH_LOG wins, and empty switches logging off":
    check logPath(some "/x/my.log", some "/s", some "/h") == some "/x/my.log"
    check logPath(some "", some "/s", some "/h").isNone
  test "XDG_STATE_HOME, if absolute; else the home directory":
    check logPath(none string, some "/s", some "/h") == some "/s/nch/nch.log"
    check logPath(none string, some "rel", some "/h") ==
      some "/h/.local/state/nch/nch.log"
    check logPath(none string, none string, some "/h") ==
      some "/h/.local/state/nch/nch.log"
  test "no home, nothing":
    check logPath(none string, none string, none string).isNone
    check logPath(none string, none string, some "").isNone

suite "log: lines":
  test "time, level, topic, text":
    check logLine(fixed(), lvInfo, "import", leDuplicate, "hello") ==
      "2026-10-26T07:33:20Z INFO  import    duplicate  hello"
    check logLine(fixed(), lvError, "x", leFailed, "bad") ==
      "2026-10-26T07:33:20Z ERROR x         failed     bad"
    check logLine(fixed(), lvInfo, "a-longer-command", leDone, "t") ==
      "2026-10-26T07:33:20Z INFO  a-longer-command  done       t"
  test "one line whatever the text":
    check '\n' notin logLine(fixed(), lvWarn, "t", leNote, "a\nb\r\nc")

suite "log: files":
  test "lines are appended, across opens":
    let d = fresh("append")
    let path = d / "sub" / "nch.log" # directory is created
    let a = openLog(path, now = fixed)
    check a.problem.isNone
    a.log(lvInfo, "map", leNote, "one")
    let b = openLog(path, now = fixed)
    b.log(lvInfo, "map", leNote, "two")
    check lines(path).len == 2
    check lines(path)[1].endsWith("two")

  test "a line is on disk when it is logged, whatever its length":
    let path = fresh("whole") / "nch.log"
    let l = openLog(path, now = fixed)
    for n in [1, 5000, 100_000]:
      l.log(lvInfo, "map", leNote, "x".repeat(n))
      check lines(path)[^1].endsWith(" " & "x".repeat(n))
    check lines(path).len == 3

  test "several processes write whole lines, none lost":
    let path = fresh("several") / "nch.log"
    var logs: seq[Log]
    for _ in 1 .. 3: # (each as a process has it: nothing shared but the file)
      logs.add openLog(path, now = fixed)
    for n in 1 .. 200:
      for k, l in logs:
        l.log(lvInfo, "map", leServed, $k & "-" & $n & " " & "y".repeat(90))
    let got = lines(path)
    check got.len == 600 and got.allIt(parseLogLine(it).isSome and it.endsWith("y"))

  test "a log rotated by another process goes on in the new file":
    let path = fresh("moved") / "nch.log"
    let server = openLog(path, now = fixed)
    server.log(lvInfo, "map", leServed, "before")
    rotate(path, maxBytes = 1)
    server.log(lvInfo, "map", leServed, "after")
    check lines(path).len == 1 and lines(path)[0].endsWith("after")
    check lines(path & ".1")[0].endsWith("before")

  test "a nil log ignores everything":
    var none: Log
    none.log(lvInfo, "map", leNote, "x")
    check not none.enabled

  test "a log that cannot be opened is disabled, with the reason":
    let d = fresh("blocked")
    writeFile(d / "file", "")
    let l = openLog(d / "file" / "nch.log") # parent is a file
    check not l.enabled
    check l.problem.get.startsWith("cannot open")
    l.log(lvInfo, "map", leNote, "x") # and nothing happens

suite "log: rotation":
  test "over the limit: .1, .2, .3, and the oldest goes":
    let d = fresh("rotate")
    let path = d / "nch.log"
    for round in 1 .. 5:
      writeFile(path, $round & " " & "x".repeat(200))
      rotate(path, maxBytes = 100, keep = 3)
      check not fileExists(path)
    check readFile(path & ".1").startsWith("5 ")
    check readFile(path & ".2").startsWith("4 ")
    check readFile(path & ".3").startsWith("3 ")
    check not fileExists(path & ".4")

  test "under the limit nothing happens":
    let d = fresh("small")
    let path = d / "nch.log"
    writeFile(path, "short")
    rotate(path, maxBytes = 100)
    check readFile(path) == "short"
    check not fileExists(path & ".1")

  test "opening rotates":
    let d = fresh("openrotate")
    let path = d / "nch.log"
    writeFile(path, "x".repeat(300))
    let l = openLog(path, maxBytes = 100, now = fixed)
    l.log(lvInfo, "map", leNote, "fresh")
    check lines(path).len == 1
    check readFile(path & ".1").len == 300

suite "logfile: what is written is read back":
  test "every level and event, any command and text, comes back with its word's place":
    for level in Level:
      for event in LogEvent:
        let raw =
          logLine(fromUnix(1_700_000_000), level, "import", event, "text with  spaces")
        let f = parseLogLine(raw).get
        check f.level == level and f.event == event and f.command == "import"
        check raw[f.levelStart ..< f.levelEnd] == ($level).strip
        check raw[f.eventStart ..< f.eventEnd] == $event
  test "a command longer than its column pushes the rest along, and is still found":
    let raw = logLine(fromUnix(1_700_000_000), lvInfo, "a-long-command", leRun, "x")
    check parseLogLine(raw).get.command == "a-long-command"
  test "other shapes are not lines":
    for other in [
      "", "2026-11-01T15:58:42Z INFO  import  /x.fit  already imported",
      "INFO import run x", "2026-11-02T10:00:00Z NOTE  import    run        x", "x",
    ]:
      check parseLogLine(other).isNone
