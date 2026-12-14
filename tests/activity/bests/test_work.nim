import std/[options, sequtils, unittest]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/altitude/stored
import nimchoo/pkg/activity/bests/[targets, windows, work]
import ../../support/bestsdata

suite "bests: a ride's":
  test "a ride's bests: each target it reaches, in order, where it began by the distance":
    # 10 m a second for 2,800 s (28 km), climbing 0.25 m a second (700 m)
    var distance, climbed: Running
    for t in 0 .. 2800:
      distance.t.add float(t)
      distance.total.add 10.0 * float(t)
      climbed.t.add float(t)
      climbed.total.add 0.25 * float(t)
    let b = bestsOf(distance, climbed)
    check b.len == 3
    check b[0].target == tg10km and b[0].window.elapsedS == 1000.0
    check b[1].target == tg25km and b[1].window.elapsedS == 2500.0
    check b[2].target == tgUp500m and b[2].window.elapsedS == 2000.0
    check b[2].startM == some(10.0 * b[2].window.startT)
    check bestsOf(Running(), climbed).mapIt(it.startM.isNone) == @[true]

suite "bests: kept":
  test "each ride once, a row for each target it reaches; a ride without the heights of the ground waits":
    let s = fresh("kept")
    defer:
      s.close()
    let a = s.ride("a", 1_000_000, 10.0) # 20 km: 10 km only
    let b = s.ride("b", 2_000_000, 15.0) # 30 km: 10 km and 25 km
    s.db.execute("delete from terrain where activity_id = :id", id = b)
    var seen: seq[(int, int)]
    let progress = proc(done, total: int) {.closure, raises: [].} =
      seen.add (done, total)
    let done = ensureBests(s, progress)
    check done == Done(rides: 1, waiting: 1) and seen == @[(1, 1)]
    check s.db.query(
      (Target, float, float),
      "select target, elapsed_s, start_m from best where activity_id = :id",
      id = a,
    ) == @[(tg10km, 1000.0, 0.0)]
    check ensureBests(s) == Done(rides: 0, waiting: 1) # (looked at once)
    writeHeights(s.db, b, UnixTime(5), [(UnixTime(5), 100.0)])
    check ensureBests(s) == Done(rides: 1, waiting: 0)
    check s.db.query(
      Target, "select target from best where activity_id = :id order by target", id = b
    ) == @[tg10km, tg25km]
