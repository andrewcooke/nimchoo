## Runs the tests (`nimble test`) in parallel: builds the program the tests run (`build/nch-test`) and the tests
## (`build/nch-tests`) at the same time, then runs the tests in shards, each a process of the same binary given the
## names of its suites (std/unittest runs only those) and a temporary directory of its own (`TMPDIR`: the tests' files
## and their cache are under it, so the shards cannot meet).  Measured 2026-11-30 on 4 cores: the builds from 28 s to 16
## s (each is mostly Nim's front end, which uses one core and reads the whole program however little changed), the run
## from 54 s to 19 s.
##
## A build that warns fails the run, its warnings shown (the output of a build that succeeds is not, so a warning would
## go unseen).  `nimble prod`, the build the author runs, is not stopped by one.
##
## Every suite is run in exactly one shard.  The names are read from the test files (`suite "NAME":`); a `suite` whose
## name cannot be run by name stops the run, as it would never run, and a suite that its shard ran no test of fails it
## (a file not imported by `tests/all.nim` has suites the binary does not hold).  Of a shard that fails only the
## failures are shown (`failures`: what the tests print otherwise, the usages and the passing tests, hid them); the
## whole output of each shard is kept, `$TMPDIR/nch-test-shard-N/output.txt`, and nothing else of it (a test process
## removes its own folder when it ends, `tests/support/env.nim`; what one ended by a Defect left is removed here).
## `nimble testdebug` still runs everything in one process (a debug build, for tracking a failure down).

import std/[os, osproc, sequtils, streams, strformat, strutils, times]

const
  programArgs = @[
    "c", "-d:release", "-d:ssl", "--checks:on", "--hints:off", "-o:build/nch-test",
    "src/nch.nim",
  ]
  testArgs = @[
    "c", "-d:release", "-d:ssl", "--checks:on", "--hints:off", "-o:build/nch-tests",
    "tests/all.nim",
  ]
  testBinary = "build/nch-tests"
  shardsPerCore {.intdefine.} = 3
    ## more shards than cores, so that the slow suites (the fuzzers, the servers) are not all in one: on 4 cores, 25.9 s
    ## with one a core, 21.9 s with two, 19.1 s with three (2026-11-30)

type Shard = object
  suites: seq[string]
  output: string
  code: int
  unrun: seq[string] ## the suites it was given that ran no test

func suitesOf*(path, text: string): tuple[names, problems: seq[string]] =
  ## The names of the suites in a test file's text, and what is wrong with any that cannot be run by its name: one that
  ## is not a plain string literal (it would never run), or that holds `::` or `*` (std/unittest's filters read them).
  for n, line in text.splitLines.toSeq:
    let s = line.strip
    if not s.startsWith("suite "):
      continue
    if not (
      s.startsWith("suite \"") and s.endsWith("\":") and s.count('"') == 2 and
      '{' notin s
    ):
      result.problems.add fmt"{path}:{n + 1}: a suite's name must be a plain literal, or it would never run: {s}"
      continue
    let name = s["suite \"".len ..^ 3]
    if "::" in name or '*' in name:
      result.problems.add fmt"{path}:{n + 1}: a suite's name cannot hold `::` or `*`: {s}"
    else:
      result.names.add name

func unrun*(output: string, assigned: seq[string]): seq[string] =
  ## The suites of `assigned` that ran no test in a shard's `output`.  std/unittest prints every suite's heading
  ## (`[Suite] NAME`), whether or not the filters chose it, and a line for each test it ran under the heading of its
  ## suite.
  var ran: seq[string]
  var current = ""
  for line in output.splitLines:
    let s = line.strip
    if s.startsWith("[Suite] "):
      current = s["[Suite] ".len ..^ 1]
    elif s.startsWith("[OK] ") or s.startsWith("[FAILED] ") or s.startsWith(
      "[SKIPPED] "
    ):
      if current notin ran:
        ran.add current
  assigned.filterIt(it notin ran)

func failures*(output: string, exitCode: int): seq[string] =
  ## What to show of a shard's `output`: each failed test (its suite and name), with what std/unittest said of it (from
  ## its first failed check or exception, and the checkpoints just before it: what the test printed before those is
  ## noise; all it printed, if neither is found); and if the shard stopped with no test failed (a Defect ends the
  ## process), the end of its output.
  const starts = ["Check failed", "Unhandled exception", "Expect Failed"]
  const tail = 40
  var suite = ""
  var since: seq[string] # (the lines since the last test's result)
  let lines = output.splitLines
  for line in lines:
    let s = line.strip
    if s.startsWith("[Suite] "):
      suite = s["[Suite] ".len ..^ 1]
      since = @[]
    elif s.startsWith("[OK] ") or s.startsWith("[SKIPPED] "):
      since = @[]
    elif s.startsWith("[FAILED] "):
      let name = s["[FAILED] ".len ..^ 1]
      result.add fmt"FAILED {suite}: {name}"
      var first = since.len
      for k, l in since:
        if starts.anyIt(it in l):
          first = k
          break
      # (the checkpoints, `checkpoint`, are printed just before the first failure, each indented four spaces)
      while first < since.len and first > 0 and since[first - 1].startsWith("    ") and
          since[first - 1].len > 4 and since[first - 1][4] != ' ':
        dec first
      result.add(
        if first < since.len:
          since[first ..^ 1]
        else:
          since
      )
      since = @[]
    else:
      since.add line
  if exitCode != 0 and result.len == 0:
    result.add fmt"the shard stopped (exit {exitCode}) with no test failed; the end of its output:"
    result.add lines[max(0, lines.len - tail) ..^ 1]

proc suiteNames(dir: string): seq[string] =
  ## The names of every suite in the test files under `dir`, each once; stops (quits) at a suite that cannot be run by
  ## name.
  for path in walkDirRec(dir):
    if path.endsWith(".nim"):
      let (names, problems) = suitesOf(path, readFile(path))
      for p in problems:
        quit "testrun: " & p, 1
      for name in names:
        if name notin result:
          result.add name

func warnings(output: string): seq[string] =
  ## The compiler's warnings in what a build printed.
  output.splitLines.filterIt(" Warning: " in it)

proc build(): bool =
  ## Both builds at once; false (said) if either fails or warns (a build that succeeds prints nothing, so a warning
  ## would go unseen; Nim has no switch that makes every warning an error).
  let started = now()
  createDir("build")
  let ps = [
    startProcess("nim", args = programArgs, options = {poUsePath, poStdErrToStdOut}),
    startProcess("nim", args = testArgs, options = {poUsePath, poStdErrToStdOut}),
  ]
  result = true
  for p in ps:
    let output = p.outputStream.readAll()
    if p.waitForExit() != 0:
      stderr.write output
      result = false
    elif warnings(output).len > 0:
      stderr.write warnings(output).join("\n") & "\n"
      stderr.write "testrun: the build warned (no warnings in any build)\n"
      result = false
    p.close()
  echo fmt"built in {(now() - started).inSeconds} s"

proc main(): int =
  if not build():
    return 1
  let suites = suiteNames("tests")
  let k = max(1, min(shardsPerCore * countProcessors(), suites.len))
  var shards = newSeq[Shard](k)
  for i, name in suites:
    shards[i mod k].suites.add name
  let started = now()
  var ps: seq[Process]
  for i, sh in shards:
    let tmp = getTempDir() / fmt"nch-test-shard-{i}"
    removeDir(tmp)
    createDir(tmp)
    # (the output to a file, so that no shard waits on a full pipe while another is read; the names as arguments of the
    # shell, so that nothing in them is read by it)
    ps.add startProcess(
      "sh",
      args =
        @[
          "-c",
          "d=\"$1\"; b=\"$2\"; o=\"$3\"; shift 3; TMPDIR=\"$d\" exec \"$b\" \"$@\" > \"$o\" 2>&1",
          "sh",
          tmp & "/",
          testBinary,
          tmp / "output.txt",
        ] & sh.suites.mapIt(it & "::*"),
      options = {poUsePath},
    )
  var ran, failed = 0
  for i, p in ps:
    shards[i].code = p.waitForExit()
    p.close()
    let tmp = getTempDir() / fmt"nch-test-shard-{i}"
    shards[i].output = readFile(tmp / "output.txt")
    for kind, path in walkDir(tmp):
      # (what a test process did not remove, ended by a Defect: only the output is kept)
      if path.extractFilename != "output.txt":
        if kind in {pcDir, pcLinkToDir}:
          removeDir(path)
        else:
          removeFile(path)
    shards[i].unrun = unrun(shards[i].output, shards[i].suites)
    let bad = shards[i].output.count("[FAILED]")
    ran += shards[i].output.count("[OK]") + bad + shards[i].output.count("[SKIPPED]")
    failed += bad
    if shards[i].code != 0 or bad > 0 or shards[i].unrun.len > 0:
      for line in failures(shards[i].output, shards[i].code):
        echo line
      for name in shards[i].unrun:
        echo fmt"testrun: no test ran in the suite '{name}' (is its file imported by tests/all.nim?)"
  let secs = (now() - started).inMilliseconds.float / 1000
  echo fmt"{ran} tests in {k} shards, {failed} failed, in {secs:.1f} s"
  if ran == 0 or failed > 0 or shards.anyIt(it.code != 0 or it.unrun.len > 0):
    return 1
  0

when isMainModule:
  quit main()
