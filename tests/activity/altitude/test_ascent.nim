import std/[math, sequtils, unittest]
import nimchoo/core/extension
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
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

  test "an import's step stores the ascent of each ride with terrain heights and none yet; ascent_m reads it":
    let s = fresh("ascent-stored")
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 9000, 5.0, eastbound(5.0), withTerrain = false)
    var seen: seq[(int, int)]
    let progress = proc(done, total: int) {.closure, raises: [].} =
      seen.add (done, total)
    check fillAscents(s.db, progress) == 1
    check seen == @[(1, 1)]
    check abs(
      s.db.scalar(float, "select ascent_m from ride_ascent where activity_id = 1") -
        120.0
    ) < 1.0
    check s.db.scalar(int, "select count(*) from ride_ascent") == 1
    check fillAscents(s.db, progress) == 0 # (nothing is left)
    # the stored figure is the one SQL gives (a new connection: the figures of one are remembered)
    s.db.execute("update ride_ascent set ascent_m = 7 where activity_id = 1")
    let again =
      openSession(s.path, allFragments, access = allAccess, extensions = extensions)
    check again.db.scalar(float, "select ascent_m(1)") == 7.0
