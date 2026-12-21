import std/[os, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ui/[live, style, vocabulary]
import nimchoo/pkg/resource/log/params as logParams
import nimchoo/pkg/spine/importer/[batch, display, events, failure, sinks]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[fitbuilder, styles]

const base = 900_000_000

let dir = getTempDir() / "nch-test-import-display"

proc bytesToFile(path: string, data: seq[byte]) =
  createDir(parentDir(path))
  var s = newString(data.len)
  for i, x in data:
    s[i] = char(x)
  writeFile(path, s)

proc tiny(startAt: int): seq[byte] =
  fitFile(
    defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)]) & b(0) &
      le32(startAt) & le32(536870912) & le32(-1073741824) &
      defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T)]) & b(1) & le32(startAt) &
      le32(startAt)
  )

proc fresh(name: string): string =
  result = dir / name
  removeDir(result)
  createDir(result)

suite "import display: the line":
  func live(s: Summary): Line =
    progressLine(importProgress(s), false)

  test "the counts of a run in progress, every one shown, so that the line keeps its shape":
    var s =
      Summary(total: 3000, imported: 3, unchanged: 1196, failed: 5, advisories: 17)
    s.failures[fkNoActivity] = 4
    s.failures[fkBadFormat] = 1
    check live(s).text ==
      "importing 3/3,000 files · duplicates 0 · unchanged 1,196 · monitor 0 · known failures 0 · " &
      "failed 5 (no activity 4, bad format 1) · advisories 17"

  test "the first count is the files imported, so that the counts add up to the files":
    let s = Summary(total: 5, imported: 1, duplicates: 1, unchanged: 2, known: 1)
    check live(s).text.startsWith("importing 1/5 files")

  test "done, the same line":
    check progressLine(importProgress(Summary(total: 2, imported: 2)), true).text ==
      "imported 2/2 files · duplicates 0 · unchanged 0 · monitor 0 · known failures 0 · failed 0 · advisories 0"

  test "a count above zero has the look of the event of the same name, a zero is hidden":
    var s = Summary(
      total: 21,
      imported: 1,
      duplicates: 2,
      unchanged: 3,
      monitor: 4,
      known: 5,
      failed: 6,
      advisories: 0,
    )
    s.failures[fkBadFormat] = 6
    let line = live(s)
    proc styleOf(prefix: string): seq[StyleName] =
      for sp in line:
        if sp.text.startsWith(prefix):
          return sp.styles
      raiseAssert "no span starting " & prefix

    check line[1].text == "1" and line[1].styles == @[style(leImported)]
    check styleOf("duplicates") == @[style(leDuplicate)]
    check styleOf("unchanged") == @[style(leUnchanged)]
    check styleOf("monitor") == @[style(leUnchanged)]
    check styleOf("known failures") == @[style(leUnchanged)]
    check styleOf("failed") == @[style(leFailed)]
    check line.anyIt(it.text.endsWith("advisories 0") and styleOf(it) == "hide")

  test "nothing imported is hidden, not good":
    check styleOf(live(Summary(total: 1, unchanged: 1))[1]) == "hide"

  test "the files that failed are warnings, with how to see them":
    var s = Summary(done: 3, imported: 2, failed: 1)
    s.failures[fkBadFormat] = 1
    check failedLines(s, true).mapIt(it.plainText) ==
      @["1 file failed (bad format 1), more: `nch log import failed --last`"]
    check failedLines(Summary(done: 1, known: 1), false).mapIt(it.plainText) ==
      @["1 file that failed before not tried again (`--slow` tries them)"]
    check failedLines(Summary(done: 1, imported: 1), true).len == 0

  test "the duplicates are counted with how to see them, when there is a log":
    let s = Summary(done: 2, imported: 1, duplicates: 1)
    check duplicateLines(s, true).mapIt(it.plainText) ==
      @["1 duplicate, more: `nch log import duplicate --last`"]
    check duplicateLines(s, false).len == 0
    check duplicateLines(Summary(done: 1, imported: 1), true).len == 0

  test "what a hint says is a command line that `nch log` accepts":
    var s = Summary(done: 3, duplicates: 1, failed: 1)
    s.failures[fkBadFormat] = 1
    for hint in [
      duplicateLines(s, true)[0].plainText, failedLines(s, true)[0].plainText
    ]:
      let command = hint[hint.find("`nch log ") + "`nch log ".len ..^ 2]
      let p = logParams.parseArgs(command.splitWhitespace, @["import", "map"])
      check p.kind == pkOk

suite "import display: a run":
  type Fake = ref object
    now: int64
    live, outs, errs: seq[string]

  proc fakeLive(f: Fake): Live =
    newLive(
      write = proc(s: string) {.closure, raises: [].} =
        f.live.add(s),
      now = proc(): int64 {.closure, raises: [].} =
        f.now,
      size = proc(): tuple[w, h: int] {.closure, raises: [].} =
        (100, 24),
      paint = Paint(painting: pnPlain),
    )

  proc run(f: Fake, d: string, advanceBy: int64): Summary =
    let st =
      openSession(d / "x.db", allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let ticker: Sink = proc(ev: ImportEvent) {.closure, raises: [].} =
      f.now += advanceBy
    let shown = liveSink(
      fakeLive(f),
      true,
      proc(l: Line) {.closure, raises: [].} =
        f.outs.add(l.plainText & "\n"),
      proc(l: Line) {.closure, raises: [].} =
        f.errs.add(l.plainText & "\n"),
    )
    importPaths(st, @[d], ImportOptions(), fanOut(@[ticker, shown]))

  test "a short run draws nothing; the done line says it all":
    let d = fresh("short")
    bytesToFile(d / "a.fit", tiny(base + 1))
    writeFile(d / "bad.fit", "junk")
    let f = Fake()
    let sum = f.run(d, 0) # the clock never moves
    check sum.imported == 1
    check sum.failed == 1
    check not f.live.join.contains("importing")
    check f.outs ==
      @[
        "done: imported 1/2 files · duplicates 0 · unchanged 0 · monitor 0 · known failures 0 · " &
          "failed 1 (bad format 1) · advisories 0\n"
      ]
    check f.errs ==
      @["warning: 1 file failed (bad format 1), more: `nch log import failed --last`\n"]

  test "a longer run draws frames that follow it, and the last one is removed":
    let d = fresh("long")
    for i in 1 .. 5:
      bytesToFile(d / ("r" & $i & ".fit"), tiny(base + i))
    writeFile(d / "r6-bad.fit", "junk")
    let f = Fake()
    discard f.run(d, 200) # every event takes 200 ms
    let drawn = f.live.join
    check drawn.startsWith("\e[?25l")
    check drawn.contains("importing ")
    check not drawn.contains("r6-bad.fit: ") # failures are not printed
    check drawn.endsWith("\e[J\e[?25h") # the region erased, the cursor back
    check f.outs.len == 1 and f.outs[0].startsWith("done: imported 5/6 files")
