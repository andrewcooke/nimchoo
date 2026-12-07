## What is kept up to date (upkeep.nim, step.nim): the tasks asked for run with those they need, in the registry's order;
## one that fails is said, makes the run fail, and does not stop the others.

import std/[os, strutils, unittest]
import nimchoo/core/[errors, extension, globals, logfile]
import nimchoo/pkg/spine/upkeep/[step, upkeep]
import nimchoo/pkg/spine/user/session
import ../../support/testglobals

let dir = getTempDir() / "nch-test-upkeep"

proc ran(name: string): seq[StepReport] =
  @[StepReport(text: "ran " & name)]

proc first(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ran("first")

proc second(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ran("second")

proc other(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ran("other")

proc failing(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  raiseStore("it broke")

proc withTasks(tasks: varargs[Upkeep]): Extensions =
  for t in tasks:
    result.add contribute(upkeepPoint, t)

proc logOf(name: string, tasks: Extensions, asked: seq[string]): (bool, string) =
  ## Whether the tasks asked for were brought up to date, and what the log says.
  let d = dir / name
  removeDir(d)
  createDir(d)
  var g = testGlobals(d / "x.db", extensions = tasks)
  g.log = openLog(d / "nch.log")
  let st = openSession(g)
  let ok = bringUpToDate(g, st, "test", quiet = true, asked)
  st.close()
  g.log.close()
  (ok, readFile(d / "nch.log"))

suite "upkeep: the tasks":
  let tasks = withTasks(
    Upkeep(name: "first", run: first, failed: "no first"),
    Upkeep(name: "other", run: other, failed: "no other"),
    Upkeep(name: "second", needs: @["first"], run: second, failed: "no second"),
  )
  test "with none asked for, all run, in the registry's order":
    let (ok, text) = logOf("all", tasks, @[])
    check ok
    check text.find("ran first") in 0 ..< text.find("ran other")
    check text.find("ran other") in 0 ..< text.find("ran second")
  test "a task asked for runs with those it needs, and the others do not":
    let (ok, text) = logOf("asked", tasks, @["second"])
    check ok
    check text.find("ran first") in 0 ..< text.find("ran second")
    check "ran other" notin text
  test "a task that fails makes the run fail, and the others still run":
    let (ok, text) = logOf(
      "fails",
      withTasks(
        Upkeep(name: "broken", run: failing, failed: "not done"),
        Upkeep(name: "other", run: other, failed: "no other"),
      ),
      @[],
    )
    check not ok
    check "ran other" in text
  test "a name that no task has is a bug":
    expect AssertionDefect:
      discard logOf("unknown", tasks, @["nothing"])
