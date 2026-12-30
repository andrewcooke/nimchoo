## `nch map` with data that belong to no package: the map needs nothing of the packages above it.  What the real ones
## give is tested with them.

import std/[json, os, strutils, unittest]
import nimchoo/core/[errors, extension, globals, line, markup]
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/map/lines
import nimchoo/pkg/view/map/command as mapCommand
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[env, testglobals]

let dir = getTempDir() / "nch-test-map"

proc world(name: string, selected = 2): tuple[db, cache: string] =
  ## A database with `selected` activities, all selected.
  removeDir(dir / name)
  result = (dir / name / "x.db", dir / name / "cache" / "user")
  putEnv("NCH_CACHE", dir / name / "cache")
  let s =
    openSession(result.db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  for i in 1 .. selected:
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
      userId = s.userId,
      name = "f" & $i,
    )
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select max(id), 0, :t, :t + 10, :t, :t + 10 from file",
      t = i * 1000,
    )
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, max(id), (select count(*) from activity_selection where user_id = :userId) from activity",
      userId = s.userId,
    )

proc selectedThings(st: Session): seq[int64] {.raises: [StoreError].} =
  st.db.query(
    int64,
    "select activity_id from activity_selection where user_id = :userId order by n",
    userId = st.userId,
  )

proc distance(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  @[(0'i64, 0.0), (10'i64, 0.01)]

proc speed(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  @[(0'i64, float(thing)), (10'i64, 7.0)]

proc nothing(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  discard

proc broken(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  raiseStore("the broken value cannot be made")

proc path(
    st: Session, thing: int64
): seq[seq[Coord]] {.nimcall, raises: [StoreError].} =
  if thing != 2:
    result = @[@[Coord(lat: 1.0, lon: float(thing))]]

proc noPlaces(
    st: Session, things: seq[int64]
): seq[Place] {.nimcall, raises: [StoreError].} =
  discard

proc routes(
    st: Session, things: seq[int64]
): FileText {.nimcall, raises: [StoreError].} =
  FileText(text: $(%things), warnings: @[~"a warning"])

proc testExtensions(withBroken = false): Extensions =
  result.add contribute(
    subjectPoint,
    Subject(
      name: mappedSubject,
      summary: ~"the things",
      selected: selectedThings,
      emptyHint: ~"select some things",
    ),
  )
  for l in [
    MapLine(name: "distance", kind: lnDistance, along: distance),
    MapLine(name: pathName, kind: lnPath, path: path),
    MapLine(name: placesName, kind: lnPlaces, places: noPlaces),
    MapLine(name: "routes", kind: lnRoutes, routes: routes),
    MapLine(name: "speed", title: "speed", kind: lnValue, make: speed),
    MapLine(name: "power", title: "power", kind: lnValue, make: nothing),
  ]:
    result.add contribute(mapLinePoint, l)
  if withBroken:
    result.add contribute(
      mapLinePoint, MapLine(name: "broken", kind: lnValue, make: broken)
    )

proc run(db: string, args: varargs[string]): int =
  ## `nch map ARGS` as given (the command serves the page unless told `--file` or `--worker`).
  mapCommand.run(testGlobals(db, extensions = testExtensions()), @args)

proc files(cache: string): seq[string] =
  if dirExists(cache):
    for f in walkFiles(cache / "*"):
      result.add f.extractFilename

suite "map: the command, with data of its own":
  test "--file makes the routes of the selection, from the data as they are":
    let w = world("basic")
    check run(w.db, "--file") == exitOk
    check files(w.cache) == @["map-routes.geojson"]
    check readFile(w.cache / "map-routes.geojson") == "[1,2]"
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection where activity_id = 1")
    s.close()
    check run(w.db, "--file") == exitOk
    check readFile(w.cache / "map-routes.geojson") == "[2]"
  test "an empty selection is said before anything is made (and before serving), and is no failure":
    let w = world("empty", selected = 0)
    check run(w.db, "--file") == exitOk
    check run(w.db) == exitOk # (serving: not started)
    check files(w.cache).len == 0
    # a page already served is made from the data as they are, empty or not
    check run(w.db, "--worker") == exitOk
  test "--worker makes the page, which lists the values that something selected has; no data":
    let w = world("worker")
    check run(w.db, "--worker") == exitOk
    check files(w.cache) == @["map-page.html"]
    let page = readFile(w.cache / "map-page.html")
    check page.contains("\"name\":\"speed\"") and "\"power\"" notin page
    check "{{" notin page
  test "--worker --data makes what the page fetches: a value, the paths (those there are), the places":
    let w = world("data")
    check run(w.db, "--worker", "--data", "speed") == exitOk
    check readFile(w.cache / "map-speed.csv") == "thing,0.00,0.01\n1,1,7\n2,2,7\n"
    check run(w.db, "--worker", "--data", "path") == exitOk
    check readFile(w.cache / "map-path.csv") == "1,0.000,1.00000,1.00000\n"
    check run(w.db, "--worker", "--data", "places") == exitOk
    check readFile(w.cache / "map-places.json") == "[]"
  test "data that there are not, or that cannot be made, is a failure":
    let w = world("broken")
    check run(w.db, "--worker", "--data", "nonesuch") == exitFailure
    let g = testGlobals(w.db, extensions = testExtensions(withBroken = true))
    check mapCommand.run(g, @["--worker", "--data", "broken"]) == exitFailure
    check files(w.cache).len == 0
  test "--things makes it of those only, of the selection, in a file of its own; with none of them selected it says so":
    let w = world("ticked")
    check run(w.db, "--worker", "--data", "speed", "--things", "2.99") == exitOk
    check files(w.cache).len == 1
    let name = files(w.cache)[0]
    check name.startsWith("map-speed-") and isCacheFileName(name)
    check readFile(w.cache / name) == "thing,0.00,0.01\n2,2,7\n"
    check run(w.db, "--worker", "--data", "speed", "--things", "1.2") == exitOk
    check files(w.cache).len == 2
    check run(w.db, "--worker", "--data", "speed", "--things", "99") == exitFailure
  test "the options go together as they should":
    let w = world("usage")
    check run(w.db, "--file", "--worker") == exitUsage
    check run(w.db, "--file", "--port", "0") == exitUsage
    check run(w.db, "climbs") == exitUsage
    check run(w.db, "--help") == exitOk
    check files(w.cache).len == 0
  test "a cache directory that cannot be made is an error":
    let w = world("blocked")
    writeFile(dir / "blocked" / "file", "")
    putEnv("NCH_CACHE", dir / "blocked" / "file" / "cache")
    check run(w.db, "--file") == exitFailure
    useTestCache()
