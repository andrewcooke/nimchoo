import std/[options, os, tables, unittest]
import nimchoo/pkg/library/hashing/hashing
import nimchoo/pkg/resource/cache/[files, unpack]

let dir = getTempDir() / "nch-test-cachefiles"

proc put(path, text: string) =
  createDir(parentDir(path))
  writeFile(path, text)

suite "cache files: kinds":
  test "names, case folded":
    var k: Kind
    check parseKind("GeoJSON", k) and k == ckGeojson
    check parseKind("downloads", k) and k == ckDownloads
    check not parseKind("data", k)
    check kindNames() == "downloads, system, geojson, csv, json, html"
  test "what is said of a use":
    check describe(Use()) == "no files"
    check describe(Use(count: 1, bytes: 12_345)) == "1 file (12kB)"
    check describe(Use(count: 12, bytes: 3_400_000)) == "12 files (3.4MB)"
    check describe(Use(count: 2, bytes: 90)) == "2 files (90B)"

suite "cache files: counting and deleting":
  setup:
    removeDir(dir)
    put(dir / "user" / "a.geojson", "12345")
    put(dir / "user" / "b.csv", "123")
    put(dir / "user" / "c.html", "<p>")
    put(dir / "system" / "d.txt", "x")
    put(dir / "data" / "geonames" / "CL.zip", "zip")
    put(dir / "server-token", "secret")
    writeFile(dir / manifestName, formatManifest({"d.txt": sha256Hex("x")}.toTable))
  test "each kind is counted on its own":
    check useOf(dir, ckGeojson) == Use(count: 1, bytes: 5)
    check useOf(dir, ckCsv) == Use(count: 1, bytes: 3)
    check useOf(dir, ckHtml) == Use(count: 1, bytes: 3)
    check useOf(dir, ckSystem) == Use(count: 1, bytes: 1)
    check useOf(dir, ckDownloads) == Use(count: 1, bytes: 3)
  test "deleting a kind leaves the others, and the token":
    check deleteKind(dir, ckCsv, everything = false) == Use(count: 1, bytes: 3)
    check not fileExists(dir / "user" / "b.csv")
    check fileExists(dir / "user" / "a.geojson") and fileExists(dir / "user" / "c.html")
    check deleteKind(dir, ckDownloads, everything = false).count == 1
    check not dirExists(dir / "data")
    check deleteKind(dir, ckSystem, everything = false).count == 1
    check not dirExists(dir / "system")
    check fileExists(dir / "server-token") and dirExists(dir / "user")
    check deleteKind(dir, ckCsv, everything = false).count == 0 # nothing left: fine
  test "a missing cache is nothing":
    removeDir(dir)
    for k in Kind:
      check useOf(dir, k).count == 0 and deleteKind(dir, k, everything = true).count == 0

suite "cache files: the author's own, in system/":
  setup:
    removeDir(dir)
    put(dir / "system" / "NOTICE", "notice")
    put(dir / "system" / "themes" / "dark.theme", "edited")
    put(dir / "system" / "themes" / "mine.theme", "my own")
    put(dir / "user" / "a.csv", "1,2")
    writeFile(
      dir / manifestName,
      formatManifest(
        {"NOTICE": sha256Hex("notice"), "themes/dark.theme": sha256Hex("as unpacked")}.toTable
      ),
    )
  test "a file is the author's unless it is what was unpacked":
    check not isAuthors(sha256Hex("a"), some(sha256Hex("a")))
    check isAuthors(sha256Hex("b"), some(sha256Hex("a"))) # (changed)
    check isAuthors(sha256Hex("a"), none(string)) # (never unpacked: put there)
  test "the files of a kind, from the top of the cache, the author's told apart":
    let files = cachedFiles(dir, ckSystem)
    check files.len == 3
    check files[0] == CachedFile(path: "system/NOTICE", bytes: 6, authors: false)
    check files[1] ==
      CachedFile(path: "system/themes/dark.theme", bytes: 6, authors: true)
    check files[2] ==
      CachedFile(path: "system/themes/mine.theme", bytes: 6, authors: true)
    check useOf(dir, ckSystem) == Use(count: 3, bytes: 18, authors: 2)
  test "only system tells the author's files apart":
    check ckSystem.tracked and not ckCsv.tracked and not ckDownloads.tracked
    check cachedFiles(dir, ckCsv) ==
      @[CachedFile(path: "user/a.csv", bytes: 3, authors: false)]
  test "deleting keeps the author's files, and the directories that hold them":
    check deleteKind(dir, ckSystem, everything = false) == Use(count: 1, bytes: 6)
    check not fileExists(dir / "system" / "NOTICE")
    check fileExists(dir / "system" / "themes" / "dark.theme") and
      fileExists(dir / "system" / "themes" / "mine.theme")
  test "with everything, the author's go too, and the directory":
    check deleteKind(dir, ckSystem, everything = true) ==
      Use(count: 3, bytes: 18, authors: 2)
    check not dirExists(dir / "system")
  test "a directory left empty goes":
    put(dir / "system" / "templates" / "map.html", "x")
    writeFile(
      dir / manifestName, formatManifest({"templates/map.html": sha256Hex("x")}.toTable)
    )
    discard deleteKind(dir, ckSystem, everything = false)
    check not dirExists(dir / "system" / "templates") and
      dirExists(dir / "system" / "themes")
