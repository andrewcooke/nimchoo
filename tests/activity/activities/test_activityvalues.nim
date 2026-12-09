## The activity's own values (activities/activityvalues.nim): the greatest speed, the best average over a window.

import std/[math, options, unittest]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/activities/activityvalues

func steps(values: openArray[float], start = 0): seq[(UnixTime, float)] =
  ## A reading a second from `start`.
  for k, v in values:
    result.add (UnixTime(start + k), v)

suite "activities: the greatest speed, the best average over a window":
  test "a spike of one reading moves it little; a steady stretch sets it":
    var vs = newSeq[float](60)
    for k in 0 ..< 60:
      vs[k] = 10.0
    vs[30] = 100.0 # (one bad reading)
    let best = bestAverage(steps(vs), 10, 5)
    check best.isSome and abs(best.get - 19.0) < 1e-9 # (90 more over 10 s)
    for k in 40 ..< 55:
      vs[k] = 20.0
    check abs(bestAverage(steps(vs), 10, 5).get - 20.0) < 1e-9 or
      abs(bestAverage(steps(vs), 10, 5).get - 19.0) < 1e-9
  test "a window does not span a gap; none when no window fits":
    let rs =
      steps([30.0, 30, 30, 30, 30], 0) &
      steps([5.0, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5], 100)
    check bestAverage(rs, 10, 5) == some(5.0)
      # (the fast stretch is too short, and the gap ends it)
    check bestAverage(steps([10.0, 20, 30]), 10, 5).isNone
    check bestAverage(@[], 10, 5).isNone
  test "the window's length is the constant":
    check speedWindowS == 10

suite "activities: the speed's spikes":
  test "a reading far above those near it goes; a stop far below them stays; sparse readings still have a speed":
    var rs = steps([30.0, 31, 29, 30, 32, 31, 30], 0)
    rs[3][1] = 30.0 + 50 / 3.6 # (50 km/h above the rest)
    check withoutSpikes(rs).len == rs.len - 1
    var stop = steps([10.0, 10, 10, 0, 0, 0, 10], 0) # (a stop: 36 km/h below, real)
    check withoutSpikes(stop).len == stop.len
    var sparse: seq[(UnixTime, float)]
    for k in 0 .. 20:
      sparse.add (UnixTime(k * 9), 10.0) # (a reading every 9 s)
    check bestAverage(sparse, speedWindowS, speedGapS) == some(10.0)
    check speedGapS == 30 and spikeKmh == 40.0
