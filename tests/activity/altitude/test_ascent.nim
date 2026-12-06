import std/[math, sequtils, unittest]
import nimchoo/core/extension
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/activity/altitude/ascent
import nimchoo/registry
import ../../support/climbdata

suite "a ride's ascent":
  test "the rises are added up, the falls and the steps without an altitude left out":
    check rises([100.0, 102.0, 101.0, NaN, 105.0, 105.0, 104.0]) == 6.0
    check rises([NaN, NaN]) == 0.0
    check rises(newSeq[float]()) == 0.0

  test "the road's climb, through SQL; null for a ride whose heights of the ground are not stored":
    let s = fresh("ascent")
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 9000, 5.0, eastbound(5.0), withTerrain = false)
    # (the road climbs 120 m, 1 km to 4 km: climbdata.altitude)
    check abs(s.db.scalar(float, "select ascent_m(1)") - 120.0) < 1.0
    check s.db.scalar(bool, "select ascent_m(2) is null")
    check s.db.scalar(bool, "select ascent_m(null) is null")

  test "offered to the activities as the value ascent":
    check "ascent" in valuesOf(extensions.get(valuePoint), "activities").mapIt(it.name)
