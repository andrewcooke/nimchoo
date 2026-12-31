## The climbs and segments on the map of the activities, with their gates and where the rides were on them
## (sectors/mapplaces.nim), from the data as they are.

import std/[os, sequtils, unittest]
import nimchoo/core/extension
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/lines
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/mapworld

let dir = getTempDir() / "nch-test-sectors-places"

proc places(db: string, things: seq[int64]): seq[Place] =
  ## What the page is told of the places, for these things.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  for kind in extensions.get(mapPlacesPoint):
    result.add kind.places(s, things)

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
