## The climbs and segments on the map of the activities, with their gates and where the rides were on them
## (sectors/mapplaces.nim), and the routes over those of a kind (sectors/mapframes.nim), from the data as they are.

import std/[json, os, sequtils, unittest]
import nimchoo/core/[access, extension, line]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/sectors/[kinds, mapframes]
import nimchoo/pkg/view/map/[frames, lines]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/mapworld

let dir = getTempDir() / "nch-test-sectors-frames"

proc places(db: string, things: seq[int64]): seq[Place] =
  ## What the page is told of the places, for these things.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  extensions.get(mapLinePoint).filterIt(it.kind == lnPlaces)[0].places(s, things)

suite "sectors places":
  test "the climbs and segments that are selected and were ridden, each with two gates and where the rides were on it":
    let w = world(dir, "places")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    check places(w.db, @[1'i64, 2]).len == 0 # (none is selected)
    withSegment(w.db)
    chooseSectors(w.db)
    let made = places(w.db, @[1'i64, 2])
    check made.mapIt((it.kind, it.name)) ==
      @[("climbs", "Cerro"), ("segments", "Avenida Holanda")]
    check made.allIt(it.gates.len == 2 and it.gates[0] != it.gates[1])
    check made[0].stretches == @[Stretch(thing: 1, start: 1.0, finish: 61.0)]
    check places(w.db, @[2'i64]).len == 0
  test "the gates follow the climb as it is":
    let w = world(dir, "gatesfollow")
    withClimb(w.db)
    withRideAlongClimb(w.db)
    chooseSectors(w.db)
    let before = places(w.db, @[1'i64])[0].gates
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update sector set route = GeomFromText('LINESTRING Z(-9.14 38.72 10, -9.12 38.73 100)', 4326)"
    )
    s.close()
    check places(w.db, @[1'i64])[0].gates != before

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
