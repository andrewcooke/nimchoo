import std/[math, unittest]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/spine/user/zones
import nimchoo/pkg/activity/ff/[calc, curve]

proc near(a, b: float, eps = 1e-9): bool =
  abs(a - b) <= eps

suite "model: the curves":
  test "one lump fades as exp(-time / tau)":
    let r = curveAt(@[(0'i64, 1.0)], 1, [0'i64, 3600, 86400, 86400 * 2]) # tau of one day
    check r[0] == 1.0 and near(r[1], exp(-1.0 / 24)) and near(r[2], exp(-1.0)) and
      near(r[3], exp(-2.0))
  test "it is the sum of what each lump has left, at any time":
    let imp = @[(17'i64, 3.0), (7300'i64, 5.0), (25001'i64, 0.5)]
    let times = @[17'i64, 18, 7299, 7300, 99999, 360000]
    let r = curveAt(imp, 7, times)
    for k, t in times:
      var want = 0.0
      for (at, x) in imp:
        if at <= t:
          want += x * exp(-float(t - at) / (7 * 86400))
      check near(r[k], want, 1e-9)
  test "before the first lump it is 0; at a lump, the lump counts":
    check curveAt(@[(100'i64, 2.0)], 7, [0'i64, 99, 100]) == @[0.0, 0.0, 2.0]
  test "nothing if there is nothing":
    check curveAt(@[], 7, [0'i64, 3600]) == @[0.0, 0.0]
  test "a longer decay time is slower":
    let imp = @[(0'i64, 1.0)]
    check curveAt(imp, 42, [86400'i64])[0] > curveAt(imp, 7, [86400'i64])[0]

suite "model: one lump a stretch is as good as a fine integration":
  test "two hours of varied heart rate, in three stretches with pauses":
    let m = defaultModel()
    var readings: seq[(UnixTime, int)]
    for t in 0 .. 7200:
      if t in 2000 .. 2300 or t in 5000 .. 5100: # (pauses, with no heart rate)
        continue
      readings.add (UnixTime(t), 120 + int(40 * sin(float(t) / 300)))
    let stretches = @[(0'i64, 1999'i64), (2301'i64, 4999'i64), (5101'i64, 7200'i64)]
    let lumps = stretchImpulse(
      readings.runsOf([]), stretches, Heart(fthr: 154, zones: defaultZones), m
    )
    # the reference: a lump for every 10 seconds
    var tens: seq[Stretch]
    for t in countup(0'i64, 7200, 10):
      tens.add (t, t + 9)
    let fine = stretchImpulse(
      readings.runsOf([]), tens, Heart(fthr: 154, zones: defaultZones), m
    )
    let times = @[7200'i64, 7200 + 3600, 7200 + 86400, 7200 + 86400 * 10]
    for tau in [m.fatigueDecayD, m.fitnessDecayD]:
      let a = curveAt(lumps, tau, times)
      let b = curveAt(fine, tau, times)
      for k in 0 ..< times.len:
        check abs(a[k] - b[k]) <= 1e-4 * b[k]
