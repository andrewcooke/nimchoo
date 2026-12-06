import std/unittest
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/activities/cadence

proc readings(values: openArray[int]): seq[(UnixTime, float)] =
  ## a reading a second
  for i, v in values:
    result.add (UnixTime(1000 + i), float(v))

proc values(r: seq[(UnixTime, float)]): seq[int] =
  for (t, v) in r:
    result.add int(v)

proc steady(v, n: int): seq[int] =
  for _ in 0 ..< n:
    result.add v

suite "cadence: the device's doublings undone":
  test "a burst at double is halved; the readings round it are not":
    let walk = steady(56, 60) & steady(117, 3) & steady(56, 60)
    check values(undoubled(readings(walk))) ==
      steady(56, 60) & @[58, 58, 58] & steady(56, 60)

  test "a climb that flips between the true value and double comes out at the true value":
    var climb: seq[int]
    for k in 0 ..< 10:
      climb.add steady(41, 6) & steady(79, 5)
    for v in values(undoubled(readings(climb))):
      check v in 39 .. 41

  test "a long doubled stretch is corrected as a whole, not only at its ends":
    let walk = steady(41, 40) & steady(78, 2) & steady(74, 50) & steady(41, 40)
    check values(undoubled(readings(walk))) ==
      steady(41, 40) & @[39, 39] & steady(37, 50) & steady(41, 40)

  test "steady readings are not halved for a few low ones beside them (no cascade)":
    # (a bike pulling away: the halving fed on itself once, and halved a steady 90)
    let ride = @[4, 27, 43, 11] & steady(91, 120) & @[43] & steady(92, 120)
    check values(undoubled(readings(ride))) == ride

  test "zeros, and readings with nothing near, are left as they are":
    check values(undoubled(readings([0, 0, 0]))) == @[0, 0, 0]
    check values(undoubled(readings(steady(56, 10) & steady(0, 10) & steady(56, 10)))) ==
      steady(56, 10) & steady(0, 10) & steady(56, 10)
    check undoubled(newSeq[(UnixTime, float)]()).len == 0

  test "after a stop, doubled readings are halved by the level from before it":
    # (by time, the 30 s after the stop held only doubled readings, and they were the baseline)
    let walk = steady(41, 40) & steady(0, 40) & steady(82, 30) & steady(41, 40)
    check values(undoubled(readings(walk))) ==
      steady(41, 40) & steady(0, 40) & steady(41, 30) & steady(41, 40)
