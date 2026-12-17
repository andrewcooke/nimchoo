import std/[options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[globals, line, tabular]
import nimchoo/pkg/library/hashing/hashing
import nimchoo/pkg/library/ui/pager
import nimchoo/pkg/resource/cache/[files, unpack]
import nimchoo/pkg/resource/cache/command as cacheCommand
import ../../support/[styles, testglobals]

let dir = getTempDir() / "nch-test-cache"

func printed(l: Tabled): seq[Line] =
  ## The listing as it is printed (its last line aside).
  l.before & l.table.linesOf & l.after

proc fresh(name: string): string =
  result = dir / name
  removeDir(result)
  createDir(result)
  putEnv("NCH_CACHE", result / "cache")
  createDir(result / "cache" / "user")
  createDir(result / "cache" / "system")
  createDir(result / "cache" / "data" / "geonames")
  writeFile(result / "cache" / "user" / "heatmap--check-ab.geojson", "{}")
  writeFile(result / "cache" / "user" / "ff--check-cd.csv", "time\n")
  writeFile(result / "cache" / "system" / "libraries.cdn", "x")
  writeFile(result / "cache" / "data" / "geonames" / "CL.zip", "zip")
  writeFile(result / "cache" / "server-token", "secret")
  writeFile(
    result / "cache" / manifestName,
    formatManifest({"libraries.cdn": sha256Hex("x")}.toTable),
  )

proc mine(d: string): string =
  ## Put a theme of the author's in the cache of `d`; its path.
  result = d / "cache" / "system" / "themes" / "mine.theme"
  createDir(parentDir(result))
  writeFile(result, "my own")

proc run(args: varargs[string]): int =
  cacheCommand.run(testGlobals("unused.db"), @args)

suite "nch cache":
  teardown:
    delEnv("NCH_CACHE")
  test "no arguments says what there is and changes nothing":
    let d = fresh("show")
    check run() == exitOk
    check fileExists(d / "cache" / "user" / "ff--check-cd.csv") and
      fileExists(d / "cache" / "data" / "geonames" / "CL.zip")
  test "--delete KIND deletes that kind only, with -y":
    let d = fresh("one")
    check run("-y", "--delete", "csv") == exitOk
    check not fileExists(d / "cache" / "user" / "ff--check-cd.csv")
    check fileExists(d / "cache" / "user" / "heatmap--check-ab.geojson") and
      fileExists(d / "cache" / "system" / "libraries.cdn")
    check run("--delete", "csv") == exitOk # nothing left: nothing asked
  test "several kinds, and all":
    let d = fresh("several")
    check run("-y", "--delete", "geojson", "downloads") == exitOk
    check not fileExists(d / "cache" / "user" / "heatmap--check-ab.geojson") and
      not dirExists(d / "cache" / "data")
    check fileExists(d / "cache" / "system" / "libraries.cdn")
    check run("-y", "--delete", "all") == exitOk
    check not dirExists(d / "cache" / "system") and
      not fileExists(d / "cache" / "user" / "ff--check-cd.csv")
    check fileExists(d / "cache" / "server-token")
  test "the database is neither touched nor made":
    let d = fresh("nodb")
    check run("-y", "--delete", "all") == exitOk
    check not fileExists("unused.db")
  test "bad arguments":
    discard fresh("bad")
    check run("--delete") == exitUsage
    check run("-y", "--delete", "data") == exitUsage
    check run("--nonesuch") == exitUsage
    check run("csv", "--delete", "html") == exitUsage
    check run("--everything") == exitUsage
    check run("csv", "--everything") == exitUsage
    check run("--help") == exitOk

  test "the author's files are kept by --delete, and said so; --everything deletes them":
    let d = fresh("yours")
    let theme = mine(d)
    check run("-y", "--delete", "system") == exitOk
    check fileExists(theme) and not fileExists(d / "cache" / "system" / "libraries.cdn")
    check run("-y", "--delete", "system") == exitOk
      # (only the author's left: nothing to delete)
    check fileExists(theme)
    check run("-y", "--delete", "system", "--everything") == exitOk
    check not fileExists(theme) and not dirExists(d / "cache" / "system")
  test "kinds list their files":
    discard fresh("list")
    check run("csv") == exitOk and run("system", "csv") == exitOk and
      run("all") == exitOk

suite "nch cache: what it shows":
  teardown:
    delEnv("NCH_CACHE")
  test "a kind that holds files of the author's is emphasised, with a note; none, no note":
    let d = fresh("summary")
    let plain = summaryListed(d / "cache", room(120)).printed
    check plain[0].text == "the cache is in " & d / "cache"
    check not plain.texts.anyIt("emphasised" in it)
    discard mine(d)
    let lines = summaryListed(d / "cache", room(120)).printed
    let system = lines.filterIt(it.text.startsWith("system"))
    check system.len == 1 and
      system[0].anyIt(it.text.contains("system") and "em" in it.styles.mapIt($it))
    check lines.filterIt(it.text.startsWith("csv"))[0].allIt(
      "em" notin it.styles.mapIt($it)
    )
    check lines[^1].text ==
      "emphasised: holds files of yours (changed or added), which --delete keeps"
  test "a kind's files are listed from the top of the cache, the author's emphasised":
    let d = fresh("files")
    discard mine(d)
    let lines = filesListed(d / "cache", @[ckSystem], room(120)).printed
    let rows = lines.texts.filterIt(it.startsWith("system/")).mapIt(it.unlinedCells[0])
    check rows == @["system/libraries.cdn", "system/themes/mine.theme"]
    check lines.filterIt(it.text.startsWith("system/themes"))[0].anyIt(
      "em" in it.styles.mapIt($it)
    )
    check lines.filterIt(it.text.startsWith("system/libraries"))[0].allIt(
      "em" notin it.styles.mapIt($it)
    )
    check lines[^1].text.startsWith("emphasised: files of yours")
    check filesListed(d / "cache", @[ckHtml], room(120)).printed.texts[^1] == "no files"
  test "the kinds that do not track the author's changes are warned of, by name":
    check untracked([ckSystem]).isNone
    check untracked([ckSystem, ckCsv, ckHtml]).get.text ==
      "changes of yours to the files of csv, html are not tracked: --delete deletes them with the rest"
