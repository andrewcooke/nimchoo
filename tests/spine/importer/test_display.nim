import std/[os, sequtils, strutils, unittest]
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

suite "import display: the lines":
  test "the counts of a run in progress":
    var s =
      Summary(total: 3000, imported: 3, unchanged: 1196, failed: 5, advisories: 17)
    s.failures[fkNoActivity] = 4
    s.failures[fkBadFormat] = 1
    check renderImport(s, 1204, "ride.fit").texts ==
      @[
        "importing 1,204 / 3,000   ride.fit",
        "imported 3 · unchanged 1,196 · failed 5 (no activity 4, bad format 1) · advisories 17",
      ]

  test "no failures and no advisories: nothing alarming":
    let ls = renderImport(Summary(total: 10, imported: 2, unchanged: 1), 4, "x.fit")
    check ls[1].text == "imported 2 · unchanged 1 · failed 0"
    check ls[1].allIt(styleOf(it) notin ["bad", "warn"])

  test "monitor files are counted hidden, apart from the failures":
    let ls = renderImport(Summary(total: 5, imported: 1, monitor: 4), 5, "x")
    check ls[1].text == "imported 1 · monitor 4 · failed 0"
    check ls[1].anyIt(it.text == "monitor 4" and styleOf(it) == "hide")

  test "duplicates, unchanged and known failures are shown apart; zeros are left out":
    check renderImport(Summary(total: 5, duplicates: 1, unchanged: 2, known: 3), 3, "x").texts[
      1
    ] == "imported 0 · duplicates 1 · unchanged 2 · known failures 3 · failed 0"
    check renderImport(Summary(total: 5), 3, "x").texts[1] == "imported 0 · failed 0"

  test "at the end there is no current file":
    check renderImport(Summary(total: 5, done: 5), 5, "").texts[0] == "importing 5 / 5"
    let first = renderImport(Summary(total: 5, done: 5), 5, "")[0]
    check first[0].text == "importing 5" and $first[0].styles[0] == "em"
      # (the number is in the title's style too)

  test "the done line is the summary":
    var s = Summary(done: 3, imported: 2, failed: 1)
    s.failures[fkBadFormat] = 1
    check readLine(s).plainText == "read: 3 files, 2 imported, 1 failed (bad format 1)"
    check readLine(Summary(done: 1, imported: 1)).plainText ==
      "read: 1 file, 1 imported, 0 failed"

  test "the hint says what to look at, only for what happened":
    check moreHint(Summary(done: 1, imported: 1), true).plainText == ""
    check moreHint(Summary(failed: 1), true).plainText ==
      "more: `nch log import failed --last`"
    check moreHint(Summary(duplicates: 1, advisories: 2, failed: 1), true).plainText ==
      "more: `nch log import failed duplicate advisory --last`"
    check moreHint(Summary(duplicates: 1), true).plainText ==
      "more: `nch log import duplicate --last`"
    check moreHint(Summary(failed: 1), false).plainText == "" # no log, no hint
    check moreHint(Summary(failed: 1), true, later = 90).plainText ==
      "90 advisories after the files were read, more: `nch log import failed advisory --last`"
    check moreHint(Summary(), true, later = 1).plainText ==
      "1 advisory after the files were read, more: `nch log import advisory --last`"

  test "what the hint says is a command line that `nch log` accepts":
    let hint =
      moreHint(Summary(duplicates: 1, advisories: 2, failed: 1), true).plainText
    check hint.startsWith("more: `nch log ") and hint.endsWith("`")
    let p = logParams.parseArgs(
      hint["more: `nch log ".len ..^ 2].splitWhitespace, @["import", "map"]
    )
    check p.problem == ""
    check p.params.filter.commands == @["import"]
    check p.params.filter.events == {leFailed, leDuplicate, leAdvisory}
    check p.params.filter.last

  test "imported is good even when it is 0":
    check styleOf(renderImport(Summary(total: 1, unchanged: 1), 1, "")[1][0]) == "good"

  test "the counts have the looks of the events of the same name":
    var s = Summary(
      total: 9,
      imported: 1,
      duplicates: 2,
      unchanged: 3,
      known: 4,
      failed: 5,
      advisories: 6,
    )
    s.failures[fkBadFormat] = 5
    let second = renderImport(s, 5, "x")[1]
    proc styleOf(prefix: string): seq[StyleName] =
      for sp in second:
        if sp.text.startsWith(prefix):
          return sp.styles
      raiseAssert "no span starting " & prefix

    check styleOf("imported") == @[style(leImported)]
    check styleOf("duplicates") == @[style(leDuplicate)]
    check styleOf("unchanged") == @[style(leUnchanged)]
    check styleOf("known failures") == @[style(leUnchanged)]
    check styleOf("failed") == @[style(leFailed)]
    check styleOf("advisories") == @[style(leAdvisory)]

  test "styles: imported good, failed bad, advisories a warning":
    var s = Summary(total: 5, imported: 1, failed: 1, advisories: 2)
    s.failures[fkBadFormat] = 1
    let second = renderImport(s, 2, "x")[1]
    check styleOf(second[0]) == "good"
    check second.anyIt(styleOf(it) == "bad" and it.text.startsWith("failed"))
    check second.anyIt(styleOf(it) == "warn" and it.text.startsWith("advisories"))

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

  test "a short run draws only the last frame, which stays, and the done line":
    let d = fresh("short")
    bytesToFile(d / "a.fit", tiny(base + 1))
    writeFile(d / "bad.fit", "junk")
    let f = Fake()
    let sum = f.run(d, 0) # the clock never moves
    check sum.imported == 1
    check sum.failed == 1
    let drawn = f.live.join
    check f.live.len == 1 # one write: the last frame
    check drawn.contains("importing 2 / 2\n")
    check drawn.contains("imported 1 · failed 1 (bad format 1)")
    check drawn.endsWith("\e[?25h") # the cursor is back
    check not drawn.contains("bad.fit") # no line per failure
    check f.outs == @["read: 2 files, 1 imported, 1 failed (bad format 1)\n"]
    check f.errs.len == 0 # (the hint is the command's last line: `moreHint`)

  test "a longer run draws frames that follow it, and the last one stays":
    let d = fresh("long")
    for i in 1 .. 5:
      bytesToFile(d / ("r" & $i & ".fit"), tiny(base + i))
    writeFile(d / "r6-bad.fit", "junk")
    let f = Fake()
    discard f.run(d, 200) # every event takes 200 ms
    let drawn = f.live.join
    check drawn.startsWith("\e[?25l")
    check drawn.contains("importing ")
    check drawn.contains("imported 5")
    check not drawn.contains("r6-bad.fit: ") # failures are not printed
    check drawn.endsWith("failed 1 (bad format 1)\n\e[J\e[?25h")
    check f.outs.len == 1
