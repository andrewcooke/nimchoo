## What `nch import` does after the files (after.nim, command.nim): every contribution is called after every import, with
## the new activities (none if there are none), and one that fails makes the run fail without undoing the import.

import std/[os, strutils, unittest]
import nimchoo/core/[errors, extension, globals, ids, logfile]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/after
import nimchoo/pkg/spine/importer/command as importCommand
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/step
import ../../support/[fitbuilder, testglobals]

const base = 900_000_000

let dir = getTempDir() / "nch-test-import-after"

proc tiny(startAt: int): string =
  ## A file of one activity of one position, as text to write.
  let data = fitFile(
    defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)]) & b(0) &
      le32(startAt) & le32(536870912) & le32(-1073741824) &
      defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T)]) & b(1) & le32(startAt) &
      le32(startAt)
  )
  for x in data:
    result.add char(x)

proc counting(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  @[StepReport(text: "called with " & $ids.len & " new")]

proc failing(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  raiseStore("it broke")

proc withSteps(steps: varargs[AfterImport]): Extensions =
  for s in steps:
    result.add contribute(afterImportPoint, s)

suite "import: after the files":
  test "each contribution is called after every import, with no new activities too":
    let d = dir / "every"
    removeDir(d)
    createDir(d / "src")
    writeFile(d / "src" / "a.fit", tiny(base + 1))
    let path = d / "nch.log"
    var g = testGlobals(
      d / "x.db",
      extensions = withSteps(AfterImport(run: counting, failed: "not counted")),
    )
    g.log = openLog(path)
    check importCommand.run(g, @["-q", d / "src"]) == exitOk
    check importCommand.run(g, @["-q", d / "src"]) == exitOk # (nothing new)
    g.log.close()
    let text = readFile(path)
    check "called with 1 new" in text and "called with 0 new" in text

  test "a contribution that fails makes the exit status 1; the others still run, and the files stay imported":
    let d = dir / "fails"
    removeDir(d)
    createDir(d / "src")
    writeFile(d / "src" / "a.fit", tiny(base + 1))
    let path = d / "nch.log"
    var g = testGlobals(
      d / "x.db",
      extensions = withSteps(
        AfterImport(run: failing, failed: "it was not done"),
        AfterImport(run: counting, failed: "not counted"),
      ),
    )
    g.log = openLog(path)
    check importCommand.run(g, @["-q", d / "src"]) == exitFailure
    g.log.close()
    let text = readFile(path)
    check "called with 1 new" in text
      # (a failure is not logged: TODO, "the screen and the log")
    let s = openSession(g)
    defer:
      s.close()
    check s.db.scalar(int, "select count(*) from activity") == 1
