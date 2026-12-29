import std/[math, options, sequtils, unittest]
import nimchoo/pkg/library/geo/geo
import nimchoo/pkg/library/time/time
import nimchoo/pkg/activity/altitude/[blend, profile]
import ../../support/fixes

const metre = 360.0 / (2.0 * PI * earthRadius)
  # degrees of longitude per metre at the equator

func at(t: int, east: float, alt = none(float)): Fix =
  ## A recorded point `east` metres from the origin, on the equator.
  Fix(t: UnixTime(t), lon: east * metre, lat: 0.0, alt: alt)

proc ride(speed: float, seconds: int, alt: proc(east: float): Option[float]): seq[Fix] =
  for s in 0 .. seconds:
    let east = speed * float(s)
    result.add at(1000 + s, east, alt(east))

func noGround(coords: openArray[Fix]): seq[Option[float]] =
  ## No height of the ground anywhere (a void): the profile is the device's.
  newSeq[Option[float]](coords.len)

func profile(coords: openArray[Fix]): Profile =
  profileOf(coords, noGround(coords))

suite "altitude: the profile of a stretch of ride, for the climbs":
  test "samples every 5 m along the ground, with position, time and altitude":
    var coords = ride(
      5.0,
      200,
      proc(e: float): Option[float] =
        some(e / 20.0),
    )
    coords.add at(1201, 1002.0, some(1002.0 / 20.0)) # 1002 m, up 50 m
    let p = profile(coords)
    check p.len == 201
    check p.step == 5.0
    check abs(p.elev[100] - 25.0) < 1e-9 and abs(p.elev[180] - 45.0) < 1e-9
      # (no terrain: the device's, as recorded)
    check abs(p.elev[200] - 50.0) < 1e-9
    check abs(p.lon[100] - 500.0 * metre) < 1e-9 and p.lat[100] == 0.0
    check abs(p.t[100] - (1000.0 + 100.0)) < 1e-6 # 500 m at 5 m/s
    check abs(p.t[200] - 1200.0) < 1e-6

  test "points that have not moved are left out; so is a stop in the middle":
    var coords = ride(
      5.0,
      100,
      proc(e: float): Option[float] =
        some(0.0),
    )
    coords.insert(at(1050, 250.0, some(0.0)), 51) # the same place twice
    coords.insert(at(1050, 250.0, some(0.0)), 51)
    let p = profile(coords)
    check p.len == 101 # 500 m: the stop adds nothing

  test "where neither has an altitude there is none made up: a gap of the device's is a gap":
    let coords = ride(
      5.0,
      200,
      proc(e: float): Option[float] =
        if e < 200.0:
          none(float) # no altitude for the first 200 m
        elif e >= 400.0 and e < 600.0:
          none(float) # ... or between 400 m and 600 m
        else:
          some(e / 10.0),
    )
    let p = profile(coords)
    check p.elev[10].isNaN and p.elev[38].isNaN # before the first altitude
    check not p.elev[60].isNaN and not p.elev[140].isNaN
    check p.elev[100].isNaN # inside the gap: nothing (the climbs do not cross it)
    check validRuns(p.elev).len == 2

  test "with no terrain the device's is used as recorded (a spike stays); with it, the detail is clipped":
    var coords = ride(
      5.0,
      200,
      proc(e: float): Option[float] =
        some(100.0),
    )
    coords[100].alt = some(150.0) # one point 50 m out
    let p = profile(coords)
    check abs(p.elev[100] - 150.0) < 1e-9 and abs(p.elev[50] - 100.0) < 1e-9
    let q = profileOf(coords, coords.mapIt(some(100.0)))
    check q.elev[100] < 100.0 + detailCapM + 1e-9

  test "the profile is the blend itself on its steps: where a position is on a step, the two agree":
    let coords = ride(
      5.0,
      400,
      proc(e: float): Option[float] =
        some(300.0 + 0.06 * e + (if e in 900.0 .. 950.0: 4.0 else: 0.0)),
    )
    let ground = coords.mapIt(some(250.0 + 0.06 * it.lon / metre))
    let p = profileOf(coords, ground)
    let b = blendStretch(coords, ground)
    check p.len in coords.len - 1 .. coords.len
      # (a position every 5 m: each on a step, to the rounding of the distances)
    for k in 0 ..< p.len:
      check abs(p.elev[k] - b[k].get) < 1e-6

  test "too little to make a profile":
    check profile(newSeq[Fix]()).len == 0
    check profile(@[at(0, 0.0, some(1.0))]).len == 0
    check profile(@[at(0, 0.0, some(1.0)), at(1, 3.0, some(2.0))]).len == 0
      # under one step

  test "the stretches without a gap":
    let n = NaN
    check validRuns(@[1.0, 2.0, 3.0]) == @[0 ..< 3]
    check validRuns(@[n, 1.0, 2.0, n, 5.0, n, 7.0, 8.0, 9.0]) ==
      @[1 ..< 3, 6 ..< 9] # (a single sample is not a stretch)
    check validRuns(newSeq[float]()).len == 0
    check validRuns(@[n, n]).len == 0

suite "altitude: the gradient along a profile":
  func heights(elev: seq[float]): Profile =
    Profile(step: 5.0, elev: elev)

  test "a steady climb has its gradient everywhere, to its ends":
    let g = heights((0 .. 40).mapIt(float(it) * 0.5)).gradients(100)
    check g.len == 41
    check g.allIt(abs(it - 10) < 1e-9)

  test "a step in the altitude is spread over the length":
    let g = heights((0 .. 60).mapIt(if it < 30: 0.0 else: 5.0)).gradients(100)
    check abs(g[30] - 5) < 1e-9
    check g[10] == 0
    check g[50] == 0

  test "nothing is worked out across a hole, nor from too little beside it":
    var elev = (0 .. 40).mapIt(float(it))
    elev[20] = NaN
    elev[24] = NaN
    let g = heights(elev).gradients(100)
    check g[20 .. 24].allIt(it.isNaN)
    check (g[0 .. 19] & g[25 .. 40]).allIt(abs(it - 20) < 1e-9)
