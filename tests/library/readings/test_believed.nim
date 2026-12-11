import std/unittest
import nimchoo/pkg/library/readings/[believed, readings]
import nimchoo/pkg/library/time/time

proc readings(values: openArray[int]): seq[(UnixTime, float)] =
  ## a reading a second
  for i, v in values:
    result.add (UnixTime(1000 + i), float(v))

func steps(values: openArray[float]): seq[(UnixTime, float)] =
  ## A reading a second.
  for k, v in values:
    result.add (UnixTime(k), v)

func undoubledOnFoot(r: openArray[(UnixTime, float)]): seq[(UnixTime, float)] =
  believed(rdCadence, r, onFoot = true)

proc values(r: seq[(UnixTime, float)]): seq[int] =
  for (t, v) in r:
    result.add int(v)

proc steady(v, n: int): seq[int] =
  for _ in 0 ..< n:
    result.add v

suite "the cadence as believed: the device's doublings undone, on foot":
  test "a burst at double is halved; the readings round it are not":
    let walk = steady(56, 60) & steady(117, 3) & steady(56, 60)
    check values(undoubledOnFoot(readings(walk))) ==
      steady(56, 60) & @[58, 58, 58] & steady(56, 60)

  test "a climb that flips between the true value and double comes out at the true value":
    var climb: seq[int]
    for k in 0 ..< 10:
      climb.add steady(41, 6) & steady(79, 5)
    for v in values(undoubledOnFoot(readings(climb))):
      check v in 39 .. 41

  test "a long doubled stretch is corrected as a whole, not only at its ends":
    let walk = steady(41, 40) & steady(78, 2) & steady(74, 50) & steady(41, 40)
    check values(undoubledOnFoot(readings(walk))) ==
      steady(41, 40) & @[39, 39] & steady(37, 50) & steady(41, 40)

  test "steady readings are not halved for a few low ones beside them (no cascade)":
    # (a bike pulling away: the halving fed on itself once, and halved a steady 90)
    let ride = @[4, 27, 43, 11] & steady(91, 120) & @[43] & steady(92, 120)
    check values(undoubledOnFoot(readings(ride))) == ride

  test "zeros, and readings with nothing near, are left as they are":
    check values(undoubledOnFoot(readings([0, 0, 0]))) == @[0, 0, 0]
    check values(
      undoubledOnFoot(readings(steady(56, 10) & steady(0, 10) & steady(56, 10)))
    ) == steady(56, 10) & steady(0, 10) & steady(56, 10)
    check undoubledOnFoot(newSeq[(UnixTime, float)]()).len == 0

  test "after a stop, doubled readings are halved by the level from before it":
    # (by time, the 30 s after the stop held only doubled readings, and they were the baseline)
    let walk = steady(41, 40) & steady(0, 40) & steady(82, 30) & steady(41, 40)
    check values(undoubledOnFoot(readings(walk))) ==
      steady(41, 40) & steady(0, 40) & steady(41, 30) & steady(41, 40)
  test "not on foot, the cadence is as recorded":
    let pedal = readings(steady(56, 10) & steady(112, 3) & steady(56, 10))
    check believed(rdCadence, pedal) == pedal

proc everySecond(t0, t1: int, bpm: proc(t: int): int): seq[(UnixTime, int)] =
  ## a reading a second from t0 to t1
  for t in t0 .. t1:
    result.add (UnixTime(t), bpm(t))

suite "the heart rate as believed: the faults of the sensor left out":
  test "a heart rate that does not change for half an hour is not a heart, all of it; one that moves is":
    let noise = everySecond(
      0,
      3 * 3600,
      proc(t: int): int =
        242 + t mod 4,
    ) # (a strap's digital noise: 242 to 245)
    let c = believedHeart(noise)
    check c.kept.len == 0 and c.flat == noise.len and c.spikes == 0
    let steadyRide = everySecond(
      0,
      3600,
      proc(t: int): int =
        140 + (t div 60) mod 10,
    ) # (a steady effort, within 9 bpm)
    check believedHeart(steadyRide).kept.len == steadyRide.len
    check flatRangeBpm == 5.0 and flatWindowS == 1800
  test "a flat stretch shorter than nine tenths of the window, or one with gaps, is kept":
    let short = everySecond(
      0,
      1500,
      proc(t: int): int =
        120,
    )
    check believedHeart(short).flat == 0
    var sparse: seq[(UnixTime, int)]
    for t in countup(0, 3600, 10):
      sparse.add (UnixTime(t), 120)
    check believedHeart(sparse).flat == 0
      # (a reading every 10 s: not covered enough to judge)
  test "a reading far from the median of those near it is a spike; a real rise is not":
    var rs = everySecond(
      0,
      120,
      proc(t: int): int =
        130 + t mod 7,
    )
    rs[60][1] = 200
    let c = believedHeart(rs)
    check c.spikes == 1 and c.flat == 0 and c.kept.len == rs.len - 1
    let rise = everySecond(
      0,
      120,
      proc(t: int): int =
        if t < 60: 120 else: 145,
    ) # (a jump of 25, held: the median follows it)
    check believedHeart(rise).spikes == 0

suite "the speed as believed":
  test "a reading far above those near it goes; a stop far below them stays":
    var rs = steps([30.0, 31, 29, 30, 32, 31, 30])
    rs[3][1] = 30.0 + 50 / 3.6 # (50 km/h above the rest)
    check believed(rdSpeed, rs).len == rs.len - 1
    let stop = steps([10.0, 10, 10, 0, 0, 0, 10]) # (a stop: 36 km/h below, real)
    check believed(rdSpeed, stop).len == stop.len
    check speedSpikeKmh == 40.0

suite "the other readings as believed":
  test "as recorded":
    let rs = steps([20.0, 21, 80, 21])
    for r in [rdTemperature, rdPower, rdDistance, rdAltitude]:
      check believed(r, rs) == rs
  test "the heart rate, through the one entry point, in whole bpm":
    var rs = steps([130.0, 131, 132, 130, 200, 131, 130, 132, 131])
    check believed(rdHeartRate, rs).len == rs.len - 1
