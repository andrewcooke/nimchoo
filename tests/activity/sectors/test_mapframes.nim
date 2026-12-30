## The frames of sectors on the map of the activities (sectors/mapframes.nim): the gates of the sectors that
## are selected and that the activities rode, from the data as they are, declaring the tables read (with those of each
## kind).

import std/[json, os, sequtils, unittest]
import nimchoo/core/[access, extension, globals, line]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/sectors/[kinds, mapframes]
import nimchoo/pkg/view/map/[frames, lines]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld]

let dir = getTempDir() / "nch-test-sectors-frames"

proc frameOf(name: string): MapFrame =
  for f in extensions.get(mapFramePoint):
    if f.subject == "activities" and f.name == name:
      return f
  raiseAssert "no such frame: " & name

suite "sectors frames: the gates":
  test "the gates of the climbs and segments that are selected and were ridden, two lines each; none is, nothing":
    let w = world(dir, "gates")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    check map(w.db, "--frames", "gates") == exitOk
    check kinds(parseFile(frameFile(w.cache, "gates"))).len == 0
    withSegment(w.db)
    chooseSectors(w.db)
    check map(w.db, "--frames", "gates") == exitOk
    let gates = parseFile(frameFile(w.cache, "gates"))["features"]
    check gates.mapIt(it["properties"]["sector"].getStr) ==
      @["climb", "climb", "segment", "segment"]
    check gates.mapIt(it["properties"]["end"].getStr) ==
      @["start", "finish", "start", "finish"]
    check gates[0]["properties"]["name"].getStr == "Cerro"
  test "the plots get where each ride was on the climbs that are selected, by its distance; none is, nothing":
    let w = world(dir, "stretches")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let l = extensions.get(mapLinePoint).filterIt(it.kind == lnStretches)[0]
    check l.stretches(s, @[1'i64, 2]).len == 0
    chooseSectors(w.db)
    let made = l.stretches(s, @[1'i64, 2])
    check made.mapIt((it.thing, it.kind, it.name, it.start, it.finish)) ==
      @[(1'i64, "climbs", "Cerro", 1.0, 61.0)]
    check l.stretches(s, @[2'i64]).len == 0
  test "the gates follow the climb as it is":
    let w = world(dir, "gatesfollow")
    withClimb(w.db)
    chooseSectors(w.db)
    proc first(): JsonNode =
      check map(w.db, "--frames", "gates") == exitOk
      parseFile(frameFile(w.cache, "gates"))["features"][0]["geometry"]["coordinates"]

    let before = first()
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update sector set route = GeomFromText('LINESTRING Z(-9.14 38.72 10, -9.12 38.73 100)', 4326)"
    )
    s.close()
    check first() != before

suite "sectors frames: they only read, and declare it":
  test "every table a frame reads is in its declaration or a kind's":
    var kindTables: seq[string]
    for k in extensions.get(sectorKindPoint):
      kindTables.add k.tables
    for name in ["gates"]:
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
      check undeclared(read, f.tables & kindTables).len == 0
  test "activities with no climbs worked out: no note (the climbs frame says it), and nothing is worked out":
    let w = world(dir, "unworked")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    check frameOf("gates").makeSelected(s).warnings.len == 0
    check s.db.scalar(int, "select count(*) from sector") == 0

suite "sectors frames: the routes over a kind's sectors":
  test "the routes of the rides over the sectors; none ridden is said, in the kind's name":
    let w = world(dir, "routes-over")
    withClimb(w.db)
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    let kind = SectorKind(name: "hills", one: "hill")
    let sector = s.db.scalar(int64, "select id from sector")
    let over = routesOver(s, @[sector], kind)
    check over.warnings.len == 0
    check kinds(parseJson(over.geojson)) ==
      @["route"] # (ride 1 went over it; ride 2 did not)
    let none = routesOver(s, @[], kind)
    check none.warnings.mapIt(it.plainText) ==
      @["you have ridden none of the selected hills"]
    check kinds(parseJson(none.geojson)).len == 0
