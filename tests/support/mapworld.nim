## A small world to draw maps of, with the real registry: two activities with routes and one without, all selected; a
## climb ridden by the first; the positions of that ride; the cells two rides went through.  Shared by the tests of the
## frames of `activities` and of `climbs` (tests/activity/activities/test_mapframes.nim,
## tests/activity/climbs/test_mapframes.nim).

import std/[json, os, strutils]
import nimchoo/core/extension
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/view/map/frames
import nimchoo/pkg/view/map/command as mapCommand
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ./[arrays, climbrows, testglobals]

proc wkt(points: int, lon0, lat0: float): string =
  ## A straight line of many points (so simplifying has something to remove).
  var pts: seq[string]
  for i in 0 ..< points:
    pts.add formatFloat(lon0 + i.float * 0.0001, ffDecimal, 7) & " " &
      formatFloat(lat0, ffDecimal, 7)
  "MULTILINESTRING((" & pts.join(", ") & "))"

proc world*(top, name: string): tuple[db, cache: string] =
  ## Two activities with routes (60 points each) and one without; all selected.  `cache` is where the files go.
  removeDir(top / name)
  result = (top / name / "x.db", top / name / "cache" / "user")
  putEnv("NCH_CACHE", top / name / "cache")
  let s =
    openSession(result.db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  for (tag, t, route) in [
    ("a", 1000, wkt(60, -9.14, 38.72)),
    ("b", 2000, wkt(60, 2.35, 48.85)),
    ("c", 3000, ""),
  ]:
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
      userId = s.userId,
      name = tag,
      sha256 = tag,
    )
    let f = s.db.scalar(int64, "select max(id) from file")
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, 0, :startT, :endT, :startT, :endT)",
      fileId = f,
      startT = t,
      endT = t + 10,
    )
    let a = s.db.scalar(int64, "select max(id) from activity")
    if route.len > 0:
      s.db.execute(
        "insert into route(activity_id, geom) values (:activityId, GeomFromText(:wkt, 4326))",
        activityId = a,
        wkt = route,
      )
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) values (:userId, :activityId, (select count(*) from activity_selection where user_id = :userId))",
      userId = s.userId,
      activityId = a,
    )

let unkept = block:
  ## The real registry without the tasks of `upkeep/tasks`: the world drawn as it was made (a task would undo what it
  ## made up: the segment of `withSegment`, a path no one rode, is dropped).
  var e: Extensions
  for p in extensions.points:
    if p != upkeepPoint.name:
      for c in extensions.contributions(p):
        e.add c
  e

proc map*(db: string, args: varargs[string]): int =
  ## `nch map ARGS --file`, with the real registry but its tasks (without `--file` the command would serve the page
  ## until stopped).
  mapCommand.run(testGlobals(db, extensions = unkept), @args & @["--file"])

proc mapKept*(db: string, args: varargs[string]): int =
  ## `nch map ARGS --file`, with the whole registry: what it draws is brought up to date first.
  mapCommand.run(testGlobals(db), @args & @["--file"])

proc mapRaw*(db: string, args: varargs[string]): int =
  ## `nch map ARGS` as given, with the real registry but its tasks.
  mapCommand.run(testGlobals(db, extensions = unkept), @args)

proc files*(cache: string): seq[string] =
  if dirExists(cache):
    for f in walkFiles(cache / "*"):
      result.add f.extractFilename

proc frameFile*(cache, frame: string, subject = "activities"): string =
  ## The GeoJSON file of a frame (the path).
  cache / ("map-" & subject & "-" & frame & ".geojson")

proc kinds*(j: JsonNode): seq[string] =
  for f in j["features"]:
    result.add f["properties"]["kind"].getStr

proc withClimb*(db: string) =
  ## A climb ridden by activity 1.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute(
    """insert into sector(length_m, name, route)
    values (1000, 'Cerro', GeomFromText('LINESTRING Z(-9.14 38.72 10, -9.13 38.72 100)', 4326))"""
  )
  s.db.climbOfLast(90.0, 9.0)
  s.db.execute(
    """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
    values (1, 1, 1, 61, 60, 0)"""
  )

proc withSegment*(db: string) =
  ## A segment ridden by activity 1, chosen (the segments selection).
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute(
    """insert into sector(length_m, name, route)
    values (1800, 'Avenida Holanda', GeomFromText('LINESTRING Z(-9.14 38.72 10, -9.13 38.72 10)', 4326))"""
  )
  let id = s.db.scalar(int64, "select last_insert_rowid()")
  s.db.execute(
    "insert into segment(sector_id, path) values (:id, 'path ' || :id)", id = id
  )
  s.db.execute(
    """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
    values (:id, 1, 1, 61, 60, 0)""",
    id = id,
  )
  s.db.execute(
    "insert into sector_selection(user_id, sector_id, n) values (:userId, :id, 0)",
    userId = s.userId,
    id = id,
  )

proc withRideAlongClimb*(db: string) =
  ## The positions of ride 1 over the climb (a point a second for the 60 s of its effort, along the climb's line).
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  var coords: seq[Coord]
  for t in 0 .. 62:
    coords.add Coord(t: UnixTime(t), lon: -9.14 + 0.01 * float(t) / 61.0, lat: 38.72)
  s.db.putTrack(1, coords)

proc withCells*(db: string) =
  ## Where the two rides went: ride 1 two cells, one of them twice, ride 2 one cell.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute(
    """insert into route_cell(activity_id, cell, in_epoch, out_epoch) values
      (1, cell(-9.14, 38.72), 1000, 1002), (1, cell(-9.13, 38.72), 1003, 1005),
      (1, cell(-9.14, 38.72), 1006, 1008), (2, cell(2.35, 48.85), 2000, 2004)"""
  )

proc selectedOf*(f: MapFrame, st: Session): seq[int64] =
  ## The user's selection of the frame's subject.
  for s in extensions.get(subjectPoint):
    if s.name == f.subject:
      return s.selected(st)
  raiseAssert "no such subject: " & f.subject

proc makeSelected*(f: MapFrame, st: Session): FrameData =
  ## The frame of the user's selection of its subject, as the map makes it.
  f.make(st, f.selectedOf(st))

proc chooseSectors*(db: string) =
  ## Every sector there is, chosen.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute(
    "insert or ignore into sector_selection(user_id, sector_id, n) select :userId, id, (select count(*) from sector_selection where user_id = :userId) + row_number() over (order by id) - 1 from sector",
    userId = s.userId,
  )
