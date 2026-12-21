import std/[algorithm, options, os, sequtils, strutils, unittest]
import zippy
import nimchoo/core/[globals, line]
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/download/[fetch, sources]
import nimchoo/pkg/spine/importer/batch
import nimchoo/pkg/spine/importer/command as importCommand
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[choochoo, fitbuilder, shims, testglobals, tiles]

proc importCmd(g: Globals, args: seq[string]): int =
  ## `nch import ARGS`
  importCommand.run(g, args)

const ride = testSource / "personal/2018-08-27-rec.fit"
const base = 900_000_000

let dir = getTempDir() / "nch-test-import-cmd"

proc bytesToFile(path: string, data: seq[byte]) =
  createDir(parentDir(path))
  var s = newString(data.len)
  for i, x in data:
    s[i] = char(x)
  writeFile(path, s)

proc tiny(startAt: int): seq[byte] =
  ## A different small activity for each `startAt` (so a different file hash).
  fitFile(
    defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)]) & b(0) &
      le32(startAt) & le32(536870912) & le32(-1073741824) &
      defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T)]) & b(1) & le32(startAt) &
      le32(startAt)
  )

proc fresh(name: string): string =
  ## An empty directory to work in.
  result = dir / name
  removeDir(result)
  createDir(result)

proc open(path: string): Session =
  openSession(path, allFragments, access = allAccess, extensions = extensions)

suite "nch import: finding files":
  test "directories are searched recursively, for .fit and .FIT only":
    let d = fresh("tree")
    bytesToFile(d / "b.fit", tiny(base + 1))
    bytesToFile(d / "sub" / "a.FIT", tiny(base + 2))
    bytesToFile(d / "sub" / "deeper" / "c.Fit", tiny(base + 3))
    writeFile(d / "notes.txt", "not a fit file")
    writeFile(d / "sub" / "README", "nor this")
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d])
    check r.imported == 3
    check r.failed == 0
    # sorted, one line per file, then the summary
    let imported = r.lines.filterIt(it.startsWith("imported"))
    check imported.len == 3
    let names = imported.mapIt(it.split("  ")[1])
    check names == names.sorted
    check r.lines[^1].startsWith("done: imported 3/3 files · ")

  test "a file given twice, or by its directory too, is imported once":
    let d = fresh("dups")
    bytesToFile(d / "a.fit", tiny(base + 1))
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d / "a.fit", d, d / "a.fit"])
    check r.imported == 1
    check r.duplicates + r.unchanged == 0
    check r.lines[^1].startsWith("done: imported 1/1 file · ")

  test "an explicit file is tried whatever it is called":
    let d = fresh("ext")
    bytesToFile(d / "ride.bin", tiny(base + 1))
    let st = open(d / "x.db")
    defer:
      st.close()
    check importReport(st, @[d / "ride.bin"]).imported == 1

  test "a path that is not there, and a directory with no FIT files":
    let d = fresh("missing")
    createDir(d / "empty")
    writeFile(d / "empty" / "x.txt", "text")
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d / "nonesuch", d / "empty"])
    check r.failed == 2
    check r.lines[0].contains("no such file or directory")
    check r.lines[1].contains("no files found that nch import reads (*.fit)")
    check r.lines[^1].startsWith("done: imported 0/2 files · ")
    check r.stderr[^1] == "warning: 2 files failed (not found 2)"

suite "nch import: a mixed run":
  test "a bad file does not stop the others, or undo them":
    let d = fresh("mixed")
    bytesToFile(d / "1-good.fit", tiny(base + 1))
    writeFile(d / "2-bad.fit", "this is not a fit file at all")
    bytesToFile(d / "3-good.fit", tiny(base + 2))
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d])
    check r.imported == 2
    check r.failed == 1
    check r.lines.anyIt(it.startsWith("failed    ") and it.contains("2-bad.fit"))
    check st.db.scalar(int, "select count(*) from activity") == 2

  test "importing again skips what is already there":
    let d = fresh("again")
    bytesToFile(d / "a.fit", tiny(base + 1))
    let st = open(d / "x.db")
    defer:
      st.close()
    discard importReport(st, @[d])
    let r = importReport(st, @[d])
    check r.imported == 0
    check r.unchanged == 1
    check r.lines[0].contains("unchanged")
    # looking at every file finds it is a file already imported
    let slow = importReport(st, @[d], ImportOptions(slow: true))
    check slow.duplicates == 1
    check slow.lines[0].contains("duplicate")

  test "quiet shows only failures and the summary":
    let d = fresh("quiet")
    bytesToFile(d / "a.fit", tiny(base + 1))
    writeFile(d / "b.fit", "junk")
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d], ImportOptions(quiet: true))
    check r.lines.len == 2
    check r.lines[0].startsWith("failed")
    check r.lines[1].startsWith("done: imported 1/2 files · ")
    check r.stderr[^1] == "warning: 1 file failed (bad format 1)"

  test "repeated advisories in a file are grouped":
    let d = fresh("warn")
    # three records in the same second: two duplicate warnings
    let body = fitFile(
      defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)]) & b(0) &
        le32(base) & le32(1) & le32(1) & b(0) & le32(base) & le32(2) & le32(2) & b(0) &
        le32(base) & le32(3) & le32(3) &
        defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T)]) & b(1) & le32(base) &
        le32(base)
    )
    bytesToFile(d / "dup.fit", body)
    let st = open(d / "x.db")
    defer:
      st.close()
    let r = importReport(st, @[d])
    check r.imported == 1
    check r.stderr.len == 1
    check r.stderr[0].contains("dup.fit")
    check r.stderr[0].contains("and 1 more like it")

suite "nch import: the command":
  test "new activities that overlap others in time are warned of, saying how to list them":
    check overlapText(1).plainText ==
      "1 new activity overlaps another of yours in time (the same ride twice?): `nch activities --duplicates` lists them"
    check overlapText(1_200).plainText.startsWith(
      "1,200 new activities overlap others of yours"
    )

  test "exit codes":
    let d = fresh("run")
    bytesToFile(d / "a.fit", tiny(base + 1))
    let g = testGlobals(d / "x.db")
    check importCommand.run(g, @["--help"]) == exitOk
    check importCommand.run(g, @[]) == exitUsage
    check importCommand.run(g, @[d, "--nonesuch"]) == exitUsage
    check importCmd(g, @["-q", d]) == exitOk
    check importCmd(g, @["-q", d]) == exitOk # skipped is not a failure
    check importCmd(g, @["-q", d / "nonesuch"]) == exitFailure
    writeFile(d / "bad.fit", "junk")
    check importCmd(g, @["-q", d]) == exitFailure

  test "the activities just imported become the selection; nothing new leaves it alone":
    let d = fresh("selects")
    createDir(d / "first")
    createDir(d / "second")
    bytesToFile(d / "first" / "a.fit", tiny(base + 1))
    bytesToFile(d / "second" / "b.fit", tiny(base + 5000))
    let g = testGlobals(d / "x.db")
    proc selectedStarts(): seq[string] =
      let s = open(d / "x.db")
      defer:
        s.close()
      for t in s.db.query(
        int64,
        "select a.start_epoch from activity_selection l join activity a on a.id = l.activity_id order by 1",
      ):
        result.add $t

    check importCmd(g, @["-q", d / "first"]) == exitOk
    check selectedStarts() == @[$(base + 1 + 631_065_600)]
    check importCmd(g, @["-q", d / "second"]) == exitOk # the selection is replaced
    check selectedStarts() == @[$(base + 5000 + 631_065_600)]
    check importCmd(g, @["-q", d / "first"]) == exitOk # nothing new: it stays
    check selectedStarts() == @[$(base + 5000 + 631_065_600)]
    check importCmd(g, @["-q", "--slow", d / "second"]) == exitOk
      # re-read, not new: it stays
    check selectedStarts() == @[$(base + 5000 + 631_065_600)]
    check importCmd(g, @["-q", d]) == exitOk # (both are known now)
    check selectedStarts() == @[$(base + 5000 + 631_065_600)]

  test "an import stores the heights of the ground and works out the climbs; without the tile, the climbs wait":
    let tile =
      sourceDir(dataDir(cacheDir().get), terrainTile) /
      fileFor(terrainTile, "N45/N45W090")
    removeFile(tile) # (offline: only a tile in the cache can be had)
    let d = fresh("climbs")
    bytesToFile(d / "a.fit", tiny(base + 1)) # (at 45°N 90°W)
    let g = testGlobals(d / "x.db")
    check importCmd(g, @["-q", d]) == exitOk
    block:
      let s = open(d / "x.db")
      defer:
        s.close()
      check s.db.scalar(int, "select count(*) from activity") == 1
      check s.db.scalar(int, "select count(*) from terrain") == 0
      check s.db.scalar(int, "select count(*) from climbs_done") == 0
    createDir(tile.parentDir)
    writeFile(tile, compress(flatTile(200), BestSpeed, dfGzip))
    bytesToFile(d / "b.fit", tiny(base + 2))
    check importCmd(g, @["-q", d]) == exitOk
    let s = open(d / "x.db")
    defer:
      s.close()
    check s.db.scalar(int, "select count(*) from terrain") == 2
    check s.db.scalar(int, "select count(*) from climbs_done") == 2

  test "an unknown user is a failure":
    let d = fresh("user")
    bytesToFile(d / "a.fit", tiny(base + 1))
    check importCmd(testGlobals(d / "x.db", "nobody"), @["-q", d]) == exitFailure

  test "the real ride goes in":
    let d = fresh("ride")
    let st = open(d / "x.db")
    let r = importReport(st, @[ride])
    check r.lines[0].endsWith("(1 activity, 1 stretch, 2,099 coordinates)")
    st.close()
