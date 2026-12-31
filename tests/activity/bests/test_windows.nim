import std/[options, unittest]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/bests/windows

func running(pairs: openArray[(float, float)]): seq[Sample] =
  for (t, x) in pairs:
    result.add (UnixTime(t), x)

suite "bests: the fastest stretch over an amount":
  test "the least time over the amount, its end interpolated so that it covers the amount exactly":
    # 10 m a second, then 20 m a second from t = 10
    var pairs: seq[(float, float)]
    for t in 0 .. 20:
      pairs.add (
        float(t), (if t <= 10: 10.0 * float(t) else: 100.0 + 20.0 * float(t - 10))
      )
    let w = fastest(running(pairs), 50.0).get
    check w.startT == 10.0 and w.elapsedS == 2.5
    let across = fastest(running(pairs), 115.0).get
    check across.startT == 10.0 and across.elapsedS == 5.75

  test "a stop counts in the time: the stretch is elapsed, not moving":
    let r = running([(0.0, 0.0), (10.0, 100.0), (70.0, 100.0), (80.0, 200.0)])
    check fastest(r, 150.0).get.elapsedS == 75.0

  test "none when the whole covers less than the amount, and equal stretches give the first":
    let r = running([(0.0, 0.0), (10.0, 100.0), (20.0, 200.0)])
    check fastest(r, 201.0).isNone
    check fastest(r, 200.0).get == Window(startT: 0.0, elapsedS: 20.0)
    check fastest(r, 100.0).get.startT == 0.0
    check fastest(running([]), 1.0).isNone
