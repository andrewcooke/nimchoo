## The routes of the activities as a file (activities/maproutes.nim), through `nch map --file`: what it has, that it is
## made from the data as they are and from the user's own selection.

import std/[json, os, sequtils, times, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/lines
import nimchoo/pkg/view/map/command as mapCommand
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[mapworld, testglobals]

let dir = getTempDir() / "nch-test-activities-routes"

suite "activities routes: the file":
  test "a feature for each route, oldest first, in one file":
    let w = world(dir, "routes")
    check map(w.db) == exitOk
    check files(w.cache) == @["map-routes.geojson"]
    let j = parseFile(routesFile(w.cache))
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
    check map(w.db) == exitOk
    check parseFile(routesFile(w.cache))["features"].len == 2
  test "none with a route is a note and an empty frame, not a failure":
    let w = world(dir, "noroute")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection")
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) values (:userId, 3, (select count(*) from activity_selection where user_id = :userId))",
      userId = s.userId,
    )
    s.close()
    check map(w.db) == exitOk # (activity 3 has no route)
    check kinds(parseFile(routesFile(w.cache))).len == 0
    let s2 =
      openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s2.close()
    for l in extensions.get(mapLinePoint):
      if l.kind == lnRoutes:
        check l.routes(s2, @[3'i64]).warnings.mapIt(it.plainText) ==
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
    check map(w.db) == exitOk
    check parseFile(routesFile(w.cache))["features"].len == 2
    check mapCommand.run(testGlobals(w.db, "bob"), @["--file"]) == exitOk
    check parseFile(routesFile(w.cache))["features"].len == 1

suite "activities routes: made as they are asked for":
  test "a map is a live view: every request is made again from the data as they are":
    let w = world(dir, "live")
    check map(w.db) == exitOk
    let path = routesFile(w.cache)
    setLastModificationTime(path, fromUnix(1_000_000_000))
    check map(w.db) == exitOk
    check getLastModificationTime(path).toUnix != 1_000_000_000
    check files(w.cache).len == 1 # (one name for the frame, whatever the data)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update route set geom = GeomFromText('MULTILINESTRING((-9.14 38.72, -9.13 38.72))', 4326) where activity_id = 1"
    )
    s.db.execute("delete from activity_selection where activity_id = 2")
    s.close()
    check map(w.db) == exitOk
    let j = parseFile(path)
    check j["features"].len == 1
    check j["features"][0]["geometry"]["coordinates"][0].len == 2
