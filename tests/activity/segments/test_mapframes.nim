## The frames of segments on the map of the activities (segments/mapframes.nim): the gates of the segments the selected
## activities have efforts on, and the efforts; each from the data as they are, each declaring the tables it reads (with
## those of each kind).

import std/[json, os, unittest]
import nimchoo/core/[access, extension, globals]
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/segments/[kinds, mapframes]
import nimchoo/pkg/view/map/frames
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld]

let dir = getTempDir() / "nch-test-segments-frames"

proc frameOf(name: string): MapFrame =
  for f in extensions.get(mapFramePoint):
    if f.subject == "activities" and f.name == name:
      return f
  raiseAssert "no such frame: " & name

suite "segments frames: gates and efforts":
  test "the efforts frame draws the part of the ride between the stored start and finish; the gates frame, two lines a climb":
    let w = world(dir, "efforts")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    check map(w.db, "--frames", "efforts", "gates") == exitOk
    let eff = parseFile(frameFile(w.cache, "efforts"))
    check kinds(eff) == @["effort"]
    let e = eff["features"][0]
    check e["properties"]["name"].getStr == "Cerro" and
      e["properties"]["activity"].getInt == 1
    check e["properties"]["elapsed"].getStr == "1m00s"
    check e["geometry"]["coordinates"].len == 61
      # (t from 1 to 61: the times of the effort)
    let gates = parseFile(frameFile(w.cache, "gates"))
    check kinds(gates) == @["gate", "gate"]
    check gates["features"][0]["properties"]["end"].getStr == "start"
    check gates["features"][1]["properties"]["end"].getStr == "finish"
    check gates["features"][0]["properties"]["segment"].getStr == "climb" and
      e["properties"]["segment"].getStr == "climb"
  test "the efforts and the gates follow the climbs and the efforts as they are":
    let w = world(dir, "effortsfollow")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    check map(w.db, "--frames", "efforts", "gates") == exitOk
    check parseFile(frameFile(w.cache, "efforts"))["features"][0]["properties"][
      "elapsed"
    ].getStr == "1m00s"
    let gateBefore =
      parseFile(frameFile(w.cache, "gates"))["features"][0]["geometry"]["coordinates"]
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("update effort set finish_epoch = 60, elapsed_s = 59")
    s.db.execute(
      "update segment set route = GeomFromText('LINESTRING Z(-9.14 38.72 10, -9.12 38.73 100)', 4326)"
    )
    s.close()
    check map(w.db, "--frames", "efforts", "gates") == exitOk
    check parseFile(frameFile(w.cache, "efforts"))["features"][0]["properties"][
      "elapsed"
    ].getStr == "59s" # (the effort moved)
    check parseFile(frameFile(w.cache, "gates"))["features"][0]["geometry"][
      "coordinates"
    ] != gateBefore # (and the gate with the climb)
  test "no efforts, and no climbs: the frames are empty and the files are still valid":
    let w = world(dir, "noefforts")
    check map(w.db, "--frames", "routes", "efforts", "gates") == exitOk
    check kinds(parseFile(frameFile(w.cache, "routes"))) == @["route", "route"]
    check kinds(parseFile(frameFile(w.cache, "efforts"))).len == 0
    check kinds(parseFile(frameFile(w.cache, "gates"))).len == 0

suite "segments frames: the line of an effort":
  proc ride(): seq[Coord] =
    ## A position a second, from t = 10, moving 0.001 degrees east a second.
    for k in 0 .. 5:
      result.add Coord(t: UnixTime(10 + k), lon: 0.001 * float(k), lat: -33.0)

  test "it starts and ends where the gates were crossed, between the positions either side":
    let p = effortPath(ride(), 11.25, 13.5)
    check p.len == 4 # (the start, the positions at 12 and 13, the finish)
    check abs(p[0].lon - 0.00125) < 1e-12 and p[0].lat == -33.0
    check p[1].lon == 0.002 and p[2].lon == 0.003
    check abs(p[3].lon - 0.0035) < 1e-12
  test "a time on a position is that position, once":
    let p = effortPath(ride(), 11.0, 13.0)
    check p.len == 3 and p[0].lon == 0.001 and p[1].lon == 0.002 and p[2].lon == 0.003
  test "a time outside the ride is taken at its first or last position; no positions, no line":
    let p = effortPath(ride(), 5.0, 99.0)
    check p[0].lon == 0.0 and p[^1].lon == 0.005 and p.len == 6 + 2
    check effortPath(@[], 1.0, 2.0).len == 0

suite "segments frames: they only read, and declare it":
  test "every table a frame reads is in its declaration or a kind's":
    var kindTables: seq[string]
    for k in extensions.get(segmentKindPoint):
      kindTables.add k.tables
    for name in ["gates", "efforts"]:
      let w = world(dir, "declared" & name)
      withClimb(w.db)
      withRideAlongClimb(w.db)
      let f = frameOf(name)
      let s = openSession(
        w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
      )
      defer:
        s.close()
      startRecording()
      discard f.make(s)
      let read = stopRecording()
      check read.len > 0
      check undeclared(read, f.tables & kindTables).len == 0
  test "activities with no climbs worked out: no note (the climbs frame says it), and nothing is worked out":
    let w = world(dir, "unworked")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    for name in ["gates", "efforts"]:
      check frameOf(name).make(s).warnings.len == 0
    check s.db.scalar(int, "select count(*) from segment") == 0
