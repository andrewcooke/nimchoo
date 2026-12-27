import std/[math, options, sequtils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/spine/series/stored as series
import nimchoo/pkg/activity/altitude/[blend, profile, stored]
import ../../support/climbdata

type Ride = object ## positions, and the device's altitude at each
  coords: seq[Coord]
  device: seq[Option[float]]

proc stretch(metres: float, every: float, device: proc(x: float): Option[float]): Ride =
  ## Positions along the equator every `every` metres, a second apart, with the device's altitude at each.
  var x = 0.0
  var t = 1000
  while x <= metres + 1e-9:
    result.coords.add Coord(t: UnixTime(t), lon: x * metre, lat: 0.0)
    result.device.add device(x)
    x += every
    inc t

iterator pairs(r: Ride): (int, Coord) =
  for i, c in r.coords:
    yield (i, c)

func blendStretch(r: Ride, ground: openArray[Option[float]]): seq[Option[float]] =
  blendStretch(r.coords, r.device, ground)

func xOf(c: Coord): float =
  c.lon / metre

proc groundAt(cs: Ride, ground: proc(x: float): Option[float]): seq[Option[float]] =
  for c in cs.coords:
    result.add ground(c.xOf)

proc flat(metres: float): proc(x: float): Option[float] =
  result = proc(x: float): Option[float] =
    some(metres)

suite "the blend":
  test "a device whose level is off follows the terrain's level":
    let cs = stretch(3000, 5, flat(900))
    let a = blendStretch(cs, cs.groundAt(flat(620)))
    for v in a:
      check abs(v.get - 620.0) < 1e-6

  test "a swing of the device in mid-ride is gone, and short detail is kept":
    # the ground climbs steadily; the device has a 3 m hump over 20 m (a bridge) and a swing of -87 m, much longer than
    # σ
    let (first, last) = (3000.0, 3000.0 + 8.0 * sigmaM)
    let ground = proc(x: float): Option[float] =
      some(600.0 + 0.01 * x)
    let device = proc(x: float): Option[float] =
      var v = 600.0 + 0.01 * x
      if x in 1000.0 .. 1020.0:
        v += 3.0
      if x in first .. last:
        v -= 87.0
      some(v)
    let cs = stretch(last + 3000.0, 5, device)
    let a = blendStretch(cs, cs.groundAt(ground))
    var hump = 0.0
    var worst = 0.0
    for i, c in cs:
      let error = a[i].get - ground(c.xOf).get
      if c.xOf in 1000.0 .. 1020.0:
        hump = max(hump, error)
      if c.xOf in first + 3.0 * sigmaM .. last - 3.0 * sigmaM:
        worst = max(worst, abs(error))
    check hump > 2.5 # (most of the 3 m kept)
    check worst < 1.0 # (gone, but at its ends, each a step: the next test)

  test "a step in the device's altitude leaves a blip about σ wide, and nothing far from it":
    let device = proc(x: float): Option[float] =
      some(if x < 2000.0: 500.0 else: 540.0)
    let cs = stretch(4000, 5, device)
    let a = blendStretch(cs, cs.groundAt(flat(500)))
    for i, c in cs:
      if abs(c.xOf - 2000.0) > 3.5 * sigmaM:
        check abs(a[i].get - 500.0) < 0.5
    check a.allIt(abs(it.get - 500.0) <= detailCapM + 1e-9) # (the clip)

  test "a device settling at switch-on, or swinging in mid-ride, is clipped to the cap; the road's shape is kept exactly":
    # the road: flat, then 8 % from 3 km to 4 km (a climb's start and end), then flat; the terrain is the road
    let road = proc(x: float): float =
      600.0 + 0.08 * clamp(x - 3000.0, 0.0, 1000.0)
    let device = proc(x: float): Option[float] =
      var v = road(x) + 40.0 # (its level is off, as it always is)
      if x < 800.0:
        v += 780.0 * (1.0 - x / 800.0) # settling: 780 m too high at the start
      if x in 6000.0 .. 6100.0:
        v -= 87.0 # a swing narrower than σ
      some(v)
    let ground = proc(x: float): Option[float] =
      some(road(x))
    let cs = stretch(8000, 5, device)
    let a = blendStretch(cs, cs.groundAt(ground))
    for i, c in cs:
      let x = c.xOf
      check abs(a[i].get - road(x)) <= detailCapM + 1e-6
      if x in 800.0 + 3.2 * sigmaM .. 6000.0 - 3.2 * sigmaM:
        # (away from the glitches: the corners at 3 and 4 km are the device's, exactly)
        check abs(a[i].get - road(x)) < 0.5

  test "a ride without the device's altitude takes the terrain, smoothed":
    let nothing = proc(x: float): Option[float] =
      none(float)
    let ground = proc(x: float): Option[float] =
      some(700.0 + 0.04 * x + (if (int(x) div 5) mod 2 == 0: 2.0 else: -2.0))
        # a slope, and a zig-zag of ±2 m every 5 m (the model's noise)
    let cs = stretch(5000, 5, nothing)
    let a = blendStretch(cs, cs.groundAt(ground))
    for i, c in cs:
      check abs(a[i].get - (700.0 + 0.04 * c.xOf)) <
        (if c.xOf in 300.0 .. 4700.0: 0.5 else: 2.5)
        # (near the ends the window is narrower, so less of the zig-zag is smoothed away: at the end, none of it)

  test "a ride without the device's altitude keeps the tops of its hills":
    let nothing = proc(x: float): Option[float] =
      none(float)
    let hill = proc(x: float): Option[float] =
      some(700.0 + 0.08 * (1500.0 - abs(x - 1500.0))) # (8 % up, then 8 % down)
    let cs = stretch(3000, 5, nothing)
    let a = blendStretch(cs, cs.groundAt(hill))
    for i, c in cs:
      check abs(a[i].get - hill(c.xOf).get) < 7.0 # (25 m, smoothed by `sigmaM`)

  test "a road the terrain has too high for some hundred metres, as where it is cut into a hillside, keeps the device's slope":
    # 4.5 % to the top at 5 km; the terrain is 8 m out half way up its last 600 m, as at the top of Cuesta Barriga
    let road = proc(x: float): float =
      600.0 + 0.045 * min(x, 5000.0)
    let device = proc(x: float): Option[float] =
      some(road(x) - 20.0)
    let ground = proc(x: float): Option[float] =
      some(road(x) + 8.0 * exp(-(((x - 4400.0) / 150.0) ^ 2)))
    let cs = stretch(8000, 5, device)
    let a = blendStretch(cs, cs.groundAt(ground))
    proc at(x: float): float =
      for i, c in cs:
        if c.xOf >= x:
          return a[i].get

    check (at(5000.0) - at(4400.0)) / 600.0 > 0.040

  test "a stretch that starts and ends on a slope keeps its height at the ends (the window shrinks there)":
    let nothing = proc(x: float): Option[float] =
      none(float)
    let slope = proc(x: float): Option[float] =
      some(700.0 + 0.10 * x)
    let cs = stretch(2000, 5, nothing)
    let a = blendStretch(cs, cs.groundAt(slope))
    for i, c in cs:
      check abs(a[i].get - slope(c.xOf).get) < 0.51
        # (not the 8 m of a window cut off on one side; the last position may lie up to a step past the last step, and
        # is read there: 5 m at 10 %)

  test "a position with no height of the ground takes its neighbours' difference":
    let ground = proc(x: float): Option[float] =
      if x in 1000.0 .. 1100.0:
        none(float)
      else:
        some(300.0)
    let cs = stretch(2000, 5, flat(250))
    let a = blendStretch(cs, cs.groundAt(ground))
    for v in a:
      check abs(v.get - 300.0) < 1e-6

  test "a device whose readings are isolated (every other position) adds nothing: the terrain alone, never NaN":
    let cs = stretch(1000, 5, flat(250))
    var sparse = cs
    for i in 0 ..< sparse.device.len:
      if i mod 2 == 1:
        sparse.device[i] = none(float)
    let a = blendStretch(sparse, sparse.groundAt(flat(300)))
    for v in a:
      check v.isSome and abs(v.get - 300.0) < 1e-6

  test "where neither has a height there is none; positions that do not move are fine":
    let nothing = proc(x: float): Option[float] =
      none(float)
    let cs = stretch(500, 5, nothing)
    check blendStretch(cs, cs.groundAt(nothing)).allIt(it.isNone)
    let still = Ride(
      coords: @[Coord(t: UnixTime(1)), Coord(t: UnixTime(2)), Coord(t: UnixTime(3))],
      device: @[some(10.0), some(12.0), none(float)],
    )
    let a = blendStretch(still, [some(20.0), some(20.0), some(20.0)])
    check abs(a[1].get - a[0].get - 2.0) < 1e-9
      # (one difference for the place: the device's detail kept)
    check a[0].get in 18.0 .. 20.0
    check a[2] == some(20.0)
    check blendStretch(
      newSeq[Coord](), newSeq[Option[float]](), newSeq[Option[float]]()
    ).len == 0

  test "a ride's altitude: by stretch, the device's level moved to the terrain's; none until its heights are stored":
    let s = fresh("terrain-blend")
    s.addRide(
      "default",
      "a",
      1000,
      5.0,
      eastbound(5.0),
      breaksAfter = @[500],
      withTerrain = false,
    )
    let id = ActivityId(1)
    check rideLayers(s.db, id).isNone
    check rideProfiles(s.db, id, readTrack(s.db, id)).isNone
    let track = block:
      var t: seq[Height]
      var i = 0
      for x in eastbound(5.0):
        t.add (UnixTime(1000 + i + (if i > 500: 59 else: 0)), altitude(x) - 50.0)
        inc i
      t
    writeHeights(s.db, id, UnixTime(1000), track)
    let positions = readTrack(s.db, id)
    let ride = rideLayers(s.db, id).get.ride
    check ride.len == 2
    for k, part in ride:
      check part.len == positions[k].len
      for i, (t, metres) in part:
        check t == positions[k][i].t
        check abs(metres - (altitude(positions[k][i].lon / metre) - 50.0)) < 0.25
          # (the blend of the device's altitude and the terrain's, on even steps)
    let profiles = rideProfiles(s.db, id, positions).get
    check profiles.len == 2
    for p in profiles:
      check p.len > 400
      for k in 0 ..< p.len:
        check abs(p.elev[k] - (altitude(p.lon[k] / metre) - 50.0)) < 0.25

  test "a part of a stretch is as it is in the whole: smoothed with what is outside it, and near an end too":
    let cs = stretch(
      6000,
      7,
      proc(x: float): Option[float] =
        if x > 2000 and x < 2100:
          none(float)
        else:
          some(900 + 30 * sin(x / 90)),
    )
    let ground = cs.groundAt(
      proc(x: float): Option[float] =
        some(600 + 50 * sin(x / 400))
    )
    let whole = profileOf(cs.coords, cs.device, ground)
    for during in [1100.0 .. 1500.0, 0.0 .. 1090.0, 1800.0 .. 9000.0]:
      let part = profileOf(cs.coords, cs.device, ground, during = during)
      let steps = toSeq(0 ..< whole.len).filterIt(whole.t[it] in during)
      check steps.len > 10
      check part.t == steps.mapIt(whole.t[it])
      check part.elev == steps.mapIt(whole.elev[it])
      check part.lon == steps.mapIt(whole.lon[it])
    check profileOf(cs.coords, cs.device, ground, during = 0.0 .. 900.0).len == 0
