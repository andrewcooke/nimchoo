## The frames of the activities on a map (activities/mapframes.nim): what each contains, that each is made from the data
## as they are and from the user's own selection, that each declares the tables it reads, and the map end to end with
## the real registry.

import std/[json, os, sequtils, strutils, times, unittest]
import nimchoo/core/[access, extension, globals, line]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/frames
import nimchoo/pkg/view/map/command as mapCommand
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld, testglobals]

let dir = getTempDir() / "nch-test-activities-frames"

proc frameOf(name: string): MapFrame =
  for f in extensions.get(mapFramePoint):
    if f.subject == "activities" and f.name == name:
      return f
  raiseAssert "no such frame: " & name

suite "activities frames: the routes":
  test "a feature for each route, oldest first, in a file named for the subject and the frame":
    let w = world(dir, "routes")
    check map(w.db, "--frames", "routes") == exitOk
    check files(w.cache) == @["map-activities-routes.geojson"]
    let j = parseFile(frameFile(w.cache, "routes"))
    check j["features"].len == 2 # (the third has no route)
    check j["features"][0]["properties"]["start"].getStr == "1970-01-01T00:16:40Z"
    check kinds(j) == @["route", "route"]
  test "a route in several parts (a ride with pauses) can be drawn":
    let w = world(dir, "parts")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update route set geom = GeomFromText('MULTILINESTRING((-9.14 38.72, -9.13 38.72), (-9.12 38.72, -9.11 38.72))', 4326) where activity_id = 1"
    )
    s.close()
    check map(w.db, "--frames", "routes") == exitOk
    check parseFile(frameFile(w.cache, "routes"))["features"].len == 2
  test "none with a route is a note and an empty frame, not a failure":
    let w = world(dir, "noroute")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection")
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) values (:userId, 3, (select count(*) from activity_selection where user_id = :userId))",
      userId = s.userId,
    )
    s.close()
    check map(w.db, "--frames", "routes") == exitOk # (activity 3 has no route)
    check kinds(parseFile(frameFile(w.cache, "routes"))).len == 0
    let s2 = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s2.close()
    check frameOf("routes").makeSelected(s2).warnings.mapIt(it.plainText) ==
      @["the activity has no route (no positions in the file)"]
  test "only the user's own selection is drawn":
    let w = world(dir, "others")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("insert into user(name, is_default) values ('bob', 0)")
    let bob = s.db.scalar(int64, "select id from user where name = 'bob'")
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, 'bobs', 'bobs', 0)",
      userId = bob,
    )
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select max(id), 0, 5000, 5010, 5000, 5010 from file"
    )
    s.db.execute(
      "insert into route(activity_id, geom) select max(id), GeomFromText('MULTILINESTRING((0 0, 1 1))', 4326) from activity"
    )
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, max(id), (select count(*) from activity_selection where user_id = :userId) from activity",
      userId = bob,
    )
    s.close()
    check map(w.db, "--frames", "routes") == exitOk
    check parseFile(frameFile(w.cache, "routes"))["features"].len == 2
    check mapCommand.run(testGlobals(w.db, "bob"), @["--frames", "routes", "--file"]) ==
      exitOk
    check parseFile(frameFile(w.cache, "routes"))["features"].len == 1

suite "activities frames: the map, with the real registry":
  test "by default the routes alone":
    let w = world(dir, "default")
    check map(w.db) == exitOk
    check files(w.cache) == @["map-activities-routes.geojson"]
  test "a map is a live view: every request is made again from the data as they are":
    let w = world(dir, "live")
    check map(w.db, "--frames", "routes") == exitOk
    let path = frameFile(w.cache, "routes")
    setLastModificationTime(path, fromUnix(1_000_000_000))
    check map(w.db, "--frames", "routes") == exitOk
    check getLastModificationTime(path).toUnix != 1_000_000_000
    check files(w.cache).len == 1 # (one name for the frame, whatever the data)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update route set geom = GeomFromText('MULTILINESTRING((-9.14 38.72, -9.13 38.72))', 4326) where activity_id = 1"
    )
    s.db.execute("delete from activity_selection where activity_id = 2")
    s.close()
    check map(w.db, "--frames", "routes") == exitOk
    let j = parseFile(path)
    check j["features"].len == 1
    check j["features"][0]["geometry"]["coordinates"][0].len == 2
  test "--worker makes the page: the routes, with their style and drawing":
    let w = world(dir, "worker")
    check mapRaw(w.db, "--worker") == exitOk
    check files(w.cache) == @["map-activities.html"]
    let page = readFile(w.cache / "map-activities.html")
    check page.contains("const frames = [{\"name\":\"routes\",\"style\":{")
    check page.contains("\"style\":{\"weight\":3,")
      # the style of the routes, in the page
    check "gap_m" notin page # (the climbs have no bands of their own here)
    check page.contains("drawers[\"activities-map-routes\"] = (") # and their drawing
  test "--worker --frame makes the data of one frame for the page":
    let w = world(dir, "workerframe")
    check mapRaw(w.db, "--worker", "--frame", "routes") == exitOk
    check files(w.cache) == @["map-activities-routes.geojson"]

suite "activities frames: each declares the tables it reads":
  test "every table the frame reads is in its declaration":
    for name in ["routes"]:
      let w = world(dir, "declared" & name)
      withCells(w.db)
      let f = frameOf(name)
      let s = openSession(
        w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
      )
      defer:
        s.close()
      let things = f.selectedOf(s)
      startRecording()
      discard f.make(s, things)
      let read = stopRecording()
      check read.len > 0
      check undeclared(read, f.tables).len == 0
