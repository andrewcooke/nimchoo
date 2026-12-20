## What is kept up to date (upkeep.nim, step.nim): the tasks asked for run with those they need, in the registry's order;
## one that fails is said, makes the run fail, and does not stop the others.

import std/[os, sequtils, strutils, unittest]
import nimchoo/core/[errors, extension, globals, line, logfile]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/[step, upkeep]
import ../../support/testglobals

let dir = getTempDir() / "nch-test-upkeep"

proc ran(name: string): seq[StepReport] =
  @[StepReport(line: plain("ran " & name))]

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

proc mixed(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  @[
    StepReport(line: plain("did it")),
    StepReport(kind: rkDetail, line: plain("how it was done")),
    StepReport(kind: rkWarning, line: plain("could not do that")),
    StepReport(kind: rkAdvisory, line: plain("a sensor's fault")),
    StepReport(kind: rkAdvisory, line: plain("another fault")),
  ]

proc failing(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  raiseStore("it broke")

proc withTasks(tasks: varargs[Upkeep]): Extensions =
  for t in tasks:
    result.add contribute(upkeepPoint, t)

proc logOf(
    name: string, tasks: Extensions, asked: seq[string], all = false
): (bool, string) =
  ## Whether the tasks asked for were brought up to date, and what the log says.
  let d = dir / name
  removeDir(d)
  createDir(d)
  var g = testGlobals(d / "x.db", extensions = tasks)
  g.log = openLog(d / "nch.log")
  let st = openSession(g)
  let ok = bringUpToDate(
    g,
    st,
    "test",
    shNothing,
    if all:
      allTasks(g)
    else:
      asked,
  ).ok
  st.close()
  g.log.close()
  (ok, readFile(d / "nch.log"))

suite "upkeep: the tasks":
  let tasks = withTasks(
    Upkeep(name: "first", run: first, failed: "no first"),
    Upkeep(name: "other", run: other, failed: "no other"),
    Upkeep(name: "second", needs: @["first"], run: second, failed: "no second"),
  )
  test "with none asked for, none run":
    let (ok, text) = logOf("none", tasks, @[])
    check ok and "ran" notin text
  test "with every one asked for, all run, in the registry's order":
    let (ok, text) = logOf("all", tasks, @[], all = true)
    check ok
    check text.find("ran first") in 0 ..< text.find("ran other")
    check text.find("ran other") in 0 ..< text.find("ran second")
  test "a task asked for runs with those it needs, and the others do not":
    let (ok, text) = logOf("asked", tasks, @["second"])
    check ok
    check text.find("ran first") in 0 ..< text.find("ran second")
    check "ran other" notin text
  test "a task runs after those it needs, wherever the registry puts it; tasks that need each other are a bug":
    proc names(ts: seq[Upkeep]): seq[string] =
      for t in ts:
        result.add t.name

    let late = @[
      Upkeep(name: "c", needs: @["b"], run: other, failed: "c"),
      Upkeep(name: "a", run: other, failed: "a"),
      Upkeep(name: "b", needs: @["a", "elsewhere"], run: other, failed: "b"),
    ]
    check names(inOrder(late)) == @["a", "b", "c"]
    let (ok, text) = logOf(
      "late",
      withTasks(
        Upkeep(name: "second", needs: @["first"], run: second, failed: "no second"),
        Upkeep(name: "first", run: first, failed: "no first"),
      ),
      @["second"],
    )
    check ok and text.find("ran first") in 0 ..< text.find("ran second")
    expect AssertionDefect:
      discard inOrder(
        @[
          Upkeep(name: "x", needs: @["y"], run: other, failed: "x"),
          Upkeep(name: "y", needs: @["x"], run: other, failed: "y"),
        ]
      )

  test "a task that fails makes the run fail, and the others still run":
    let (ok, text) = logOf(
      "fails",
      withTasks(
        Upkeep(name: "broken", run: failing, failed: "not done"),
        Upkeep(name: "other", run: other, failed: "no other"),
      ),
      @[],
      all = true,
    )
    check not ok
    check "ran other" in text
  test "what a task did is saved, its warnings and advisories warned of; a view is given only those":
    let (ok, text) = logOf(
      "kinds", withTasks(Upkeep(name: "mixed", run: mixed, failed: "no")), @["mixed"]
    )
    check ok
    let lines = text.splitLines
    check lines.anyIt("saved" in it and "did it" in it)
    check lines.anyIt("saved" in it and "how it was done" in it)
    for warned in ["could not do that", "a sensor's fault", "another fault"]:
      check lines.anyIt("advisory" in it and warned in it)
    let d = dir / "kinds-view"
    removeDir(d)
    createDir(d)
    let g = testGlobals(
      d / "x.db",
      extensions =
        withTasks(Upkeep(name: "mixed", keeps: @["kept"], run: mixed, failed: "no")),
    )
    let st = openSession(g)
    defer:
      st.close()
    check upkept(g, st, "test", @["kept"]).mapIt(it.text) ==
      @["could not do that", "a sensor's fault", "another fault"]
  test "a view runs the tasks that write what it reads, or what a view it reads reads":
    let g = testGlobals(
      dir / "reading.db",
      extensions = withTasks(
        Upkeep(name: "named", keeps: @["activity_all"], run: other, failed: "a"),
        Upkeep(name: "tagging", keeps: @["tag", "x"], run: other, failed: "b"),
        Upkeep(name: "idle", run: other, failed: "c"),
      ),
    )
    check tasksReading(g, @["x"]) == @["tagging"]
    check tasksReading(g, @["activity", "tagged"]) ==
      @["named", "tagging"]
        # (the views `activity` and `tagged` read `activity_all` and `tag`)
    check tasksReading(g, @["series"]).len == 0
  test "the screen counts the advisories, and says how to see them":
    check advisoryLine("import", 7, true).plainText ==
      "7 advisories, more: `nch log import advisory --last`"
    check advisoryLine("plot", 1, true).text.startsWith("1 advisory,")
    check advisoryLine("plot", 2, false).plainText == "2 advisories"
      # (no log to see them in)
  test "a name that no task has is a bug":
    expect AssertionDefect:
      discard logOf("unknown", tasks, @["nothing"])
