## The frames of the climbs on a map (climbs/mapframes.nim): the climbs the selected activities went up, and the climbs
## subject's; each from the data as they are, each declaring the tables it reads.

import std/[json, os, sequtils, strutils, unittest]
import nimchoo/core/[access, extension, globals, line]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/frames
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld]

let dir = getTempDir() / "nch-test-climbs-frames"

proc frameOf(name: string): MapFrame =
  for f in extensions.get(mapFramePoint):
    if f.subject == "activities" and f.name == name:
      return f
  raiseAssert "no such frame: " & name

suite "climbs frames: the climbs":
  test "the climbs the selected activities went up are a frame of their own":
    let w = world(dir, "climbs")
    withClimb(w.db)
    check map(w.db) == exitOk
    check kinds(parseFile(frameFile(w.cache, "routes"))) == @["route", "route"]
    let j = parseFile(frameFile(w.cache, "climbs"))
    check kinds(j) == @["climb"]
    let c = j["features"][0]["properties"]
    check c["name"].getStr == "Cerro" and c["facts"].getStr.contains("+90m·4cat, ") and
      c["gain_m"].getInt == 90
  test "the climbs follow the data as they are: a rename, a gain (and so a category), a retiring":
    let w = world(dir, "live")
    withClimb(w.db)
    check map(w.db, "--frames", "climbs") == exitOk
    let path = frameFile(w.cache, "climbs")
    for (sql, expected) in [
      ("update sector set name = 'Renamed'", "Renamed"),
      ("update climb set gain_m = 900", "Hcat"),
    ]:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      s.db.execute(sql)
      s.close()
      check map(w.db, "--frames", "climbs") == exitOk
      check expected in readFile(path)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("update sector set retired = 1")
    s.close()
    check map(w.db, "--frames", "climbs") == exitOk
    check kinds(parseFile(path)).len == 0 # (no climb now)
  test "routes alone work out no climbs":
    let w = world(dir, "routesonly")
    withClimb(w.db)
    check map(w.db, "--frames", "routes") == exitOk
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check s.db.scalar(int, "select count(*) from climbs_done") == 0

suite "climbs frames: they only read":
  test "activities with no climbs worked out are a note, and nothing is worked out":
    let w = world(dir, "unworked")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    let made = frameOf("climbs").makeSelected(s)
    check made.warnings.mapIt(it.plainText) ==
      @["3 activities have no climbs worked out (run `nch climbs` to work them out)"]
    check made.warnings[0].anyIt(
      it.text == "nch climbs" and it.styles == @[styleName"code"]
    ) # (what is typed is drawn as code on the page, as the plot's warnings are)
    check s.db.scalar(int, "select count(*) from climbs_done") == 0
    check s.db.scalar(int, "select count(*) from sector") == 0
  test "no note when the selected activities are worked out":
    let w = world(dir, "worked")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    s.db.execute("insert into climbs_done(activity_id) select id from activity")
    check frameOf("climbs").makeSelected(s).warnings.len == 0

suite "climbs frames: each declares the tables it reads":
  test "every table the frame reads is in its declaration":
    for name in ["climbs", "routes"]:
      let w = world(dir, "declared" & name)
      withClimb(w.db)
      withRideAlongClimb(w.db)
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

suite "climbs frames: the climbs subject":
  proc chooseClimb(db: string) =
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) select :userId, id, (select count(*) from sector_selection where user_id = :userId) + row_number() over (order by id) - 1 from sector",
      userId = s.userId,
    )

  test "an empty climbs selection is said, and nothing is made (no failure)":
    let w = world(dir, "subject-empty")
    withClimb(w.db)
    check map(w.db, "climbs") == exitOk
    check not fileExists(frameFile(w.cache, "climbs", "climbs"))

  test "the climbs of the selection, their gates, and the routes of the rides up them":
    let w = world(dir, "subject")
    withClimb(w.db)
    chooseClimb(w.db)
    check map(w.db, "climbs", "--frames", "climbs", "gates", "routes") == exitOk
    check kinds(parseFile(frameFile(w.cache, "climbs", "climbs"))) == @["climb"]
    check kinds(parseFile(frameFile(w.cache, "gates", "climbs"))).len == 2
    check kinds(parseFile(frameFile(w.cache, "routes", "climbs"))) ==
      @["route"] # (ride 1 went up it; ride 2 did not)

  test "each of the climbs subject's frames declares the tables it reads":
    let w = world(dir, "subject-declared")
    withClimb(w.db)
    chooseClimb(w.db)
    var n = 0
    for f in extensions.get(mapFramePoint):
      if f.subject != "climbs":
        continue
      inc n
      checkpoint f.name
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
    check n >= 3

  test "the climbs subject's frames do not read the activities' selection":
    let w = world(dir, "subject-own")
    withClimb(w.db)
    chooseClimb(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection")
    s.close()
    check map(w.db, "climbs", "--frames", "climbs") == exitOk
    check kinds(parseFile(frameFile(w.cache, "climbs", "climbs"))) == @["climb"]

suite "map: of one thing":
  test "one ride, or one climb, whatever is selected, in files of its own; the page is called by it":
    let w = world(dir, "one")
    withClimb(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection")
    let climb = s.db.scalar(int64, "select id from sector")
    s.close()
    check mapRaw(w.db, "activities", "--worker", "--thing", "2") == exitOk
    check mapRaw(w.db, "activities", "--worker", "--frame", "routes", "--thing", "2") ==
      exitOk
    check mapRaw(w.db, "climbs", "--worker", "--frame", "climbs", "--thing", $climb) ==
      exitOk
    check " (map)</title>" in readFile(w.cache / "map-activities-2.html")
    let routes = parseFile(w.cache / "map-activities-routes-2.geojson")
    check routes["features"].len == 1
    check routes["features"][0]["properties"]["start"].getStr == "1970-01-01T00:33:20Z"
    check parseFile(w.cache / ("map-climbs-climbs-" & $climb & ".geojson"))["features"].len ==
      1
  test "a thing that is not there (a page from before a rebuild) is said":
    let w = world(dir, "gone")
    check mapRaw(w.db, "activities", "--worker", "--thing", "99") == exitFailure
    check mapRaw(w.db, "activities", "--worker", "--frame", "routes", "--thing", "99") ==
      exitFailure
