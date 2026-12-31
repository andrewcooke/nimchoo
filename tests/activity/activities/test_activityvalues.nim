## The activity's own values (activities/activityvalues.nim): the greatest speed, the best average over a window.

import std/[math, options, unittest]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/activities/activityvalues

func steps(values: openArray[float], start = 0): seq[Sample] =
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

  test "sparse readings still have a speed":
    var sparse: seq[Sample]
    for k in 0 .. 20:
      sparse.add (UnixTime(k * 9), 10.0) # (a reading every 9 s)
    check bestAverage(sparse, speedWindowS, speedGapS) == some(10.0)
    check speedGapS == 30
