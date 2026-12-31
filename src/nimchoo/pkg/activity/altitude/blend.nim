## A ride's altitude: the device's and the terrain's blended, a complementary filter over
## distance,
##
##     altitude = smooth_σ(terrain) + clip(device − smooth_σ(device), ±detailCapM)
##
## so that above σ it follows the terrain (the level, the drift between rides) and below σ it keeps the barometer's
## detail (short ramps, the corner where a climb starts, a bridge rather than the river under it).  The detail is
## clipped, point by point (no averaging: what is under the cap is kept exactly), because a device also glitches by
## hundreds of metres over hundreds of metres (settling at switch-on, swings in mid-ride where the GPS is poor: among
## the tall buildings of Providencia and Las Condes), which σ alone lets through; a clip and not a cut, so that the line
## never jumps.  Where the device has no altitude (a ride without one) it is the terrain, smoothed only as much as its
## noise needs (`bareSigmaM`); where the terrain has none (a void: rare, the tiles' voids are filled) it is the
## device's.
##
## Worked out within each stretch of riding (never across a break: series/stored.readTrack), over the distance along
## the ground (from the positions): the values are put on even steps of `stepM` (straight lines between the positions
## that have one), and smoothed by a Gaussian of `sigmaM` that ignores the steps with none (each sum divided by the
## weights of the values it had).  The result is on those steps (`profileOf`: a `Profile`, one for each stretch of the
## ride, `rideProfiles`), for all that needs an altitude: the climbs, the ascent, the plots.  Pure, but for
## `rideProfiles`, which reads the database.

import std/[math, options, sequtils]
import ../../../core/[errors, ids]
import ../../library/geo/geo
import ../../library/readings/readings
import ../../library/ride/coord
import ../../library/time/time
import ../../resource/db/store
import ../../spine/series/stored as series
import ./[profile, stored]

{.push raises: [].}

const
  sigmaM* = 400.0
    ## the scale (metres along the ground) above which the terrain is followed and below which the device is.  The
    ## terrain's heights are out by some metres for hundreds of metres where a road is cut into a hillside, the same on
    ## every ride, which a smaller σ takes for the road's (a climb then stops short of its top); a larger one lets
    ## through more of the device's drift
  bareSigmaM = 100.0
    ## the scale the terrain is smoothed by in a stretch with no device's altitude: enough for the terrain's noise, as
    ## nothing gives back the shape that `sigmaM` would take from the road (the tops rounded off, by up to 17 m)
  reach = 3.0 ## the smoothing looks this many σ either side
  detailCapM* = 20.0
    ## the most the device's detail may add to the terrain, up or down (metres).  A corner where the gradient changes by
    ## Δg gives about 0.4 σ Δg (16 m for 10 %), so a smaller cap cuts the tops off real climbs; a larger one lets a
    ## glitch (tens to hundreds of metres) make a climb

  always = -Inf .. Inf ## the times of a whole ride

func distances(coords: openArray[Coord]): seq[float] =
  ## The distance along the ground to each position from the first.
  result = newSeq[float](coords.len)
  for i in 1 ..< coords.len:
    let (a, b) = (coords[i - 1], coords[i])
    result[i] = result[i - 1] + haversine(a.lon, a.lat, b.lon, b.lat)

func onSteps(d: openArray[float], v: openArray[Option[float]], n: int): seq[float] =
  ## The values at the `n` steps 0, `stepM`, 2 `stepM` ...: a straight line between two positions in a row that have
  ## one, NaN where either has none and beyond the ends.
  result = newSeq[float](n)
  var i = 0
  for k in 0 ..< n:
    let x = float(k) * stepM
    while i + 1 < d.len and d[i + 1] < x:
      inc i
    result[k] =
      if i + 1 >= d.len:
        (if d[i] == x and v[i].isSome: v[i].get else: NaN)
      elif v[i].isNone or v[i + 1].isNone:
        NaN
      elif d[i + 1] == d[i]:
        v[i + 1].get
      else:
        let u = max(0.0, min(1.0, (x - d[i]) / (d[i + 1] - d[i])))
        v[i].get + u * (v[i + 1].get - v[i].get)

func smoothed*(x: openArray[float], sigma: float, wanted: Slice[int]): seq[float] =
  ## At each of the steps `wanted`, the Gaussian of σ = `sigma` metres over all the steps, leaving out the NaNs (the
  ## weights of those used make the sum); NaN where there is nothing within reach.  Near an end of the stretch the
  ## window shrinks to stay even about the step (the last step is not averaged at all): a window cut off on one side
  ## would average only the higher (or lower) side of a slope, and lose about 0.8 σ × the gradient where a climb starts
  ## or ends at a break (reflecting the ends or fitting a line found nearly the same climbs).
  let s = sigma / stepM
  let r = int(ceil(reach * s))
  var w = newSeq[float](r + 1)
  for j in 0 .. r:
    w[j] = exp(-0.5 * (float(j) / s) ^ 2)
  result = newSeqOfCap[float](wanted.len)
  for k in wanted:
    var (sum, weight) = (0.0, 0.0)
    let half = min(r, min(k, x.high - k))
    for j in k - half .. k + half:
      if not x[j].isNaN:
        sum += w[abs(j - k)] * x[j]
        weight += w[abs(j - k)]
    result.add(
      if weight > 0:
        sum / weight
      else:
        NaN
    )

func smoothed*(x: openArray[float], sigma: float): seq[float] =
  ## The same at every step.
  smoothed(x, sigma, 0 .. x.high)

func stepsIn(d: seq[float]): int =
  ## How many steps a stretch has (`d`: the distance to each position).
  int(floor(d[^1] / stepM)) + 1

func smoothedSteps(
    device, ground: openArray[Option[float]], d: seq[float], wanted: Slice[int]
): tuple[terrain, level, device: seq[float]] =
  ## On the steps `wanted` of a stretch (`d`: the distance to each position): the terrain smoothed, the device smoothed
  ## (its level), and the device as it is.  Where the device has none the terrain is smoothed less (`bareSigmaM`).
  let n = stepsIn(d)
  let bare = device.allIt(it.isNone)
  let device = onSteps(d, device, n)
  let sigma = if bare: bareSigmaM else: sigmaM
  (
    smoothed(onSteps(d, ground, n), sigma, wanted),
    smoothed(device, sigma, wanted),
    device[wanted],
  )

func profileOf*(
    coords: openArray[Coord], device, ground: openArray[Option[float]], during = always
): Profile =
  ## The stretch on the blend's own steps, as whatever needs an altitude has it: at each, the position and the time
  ## (straight lines between the positions) and the altitude, the terrain smoothed and the device's detail there
  ## clipped to ±`detailCapM` (the device's as it is in a void of the terrain); NaN where neither has one.  Only the
  ## steps `during` those times (Unix seconds), as they are in the whole.  Empty if the stretch is shorter than a
  ## step.
  doAssert coords.len == device.len and coords.len == ground.len,
    "an altitude of the device and a height of the ground (or none) for each position"
  result.step = stepM
  if coords.len < 2:
    return
  let d = distances(coords)
  if d[^1] < stepM:
    return
  let n = stepsIn(d)
  var lon, lat, t: seq[Option[float]]
  for c in coords:
    lon.add some(c.lon)
    lat.add some(c.lat)
    t.add some(float(int64(c.t)))
  let times = onSteps(d, t, n)
  var wanted = 0 ..< n
  while wanted.len > 0 and times[wanted.a] < during.a:
    inc wanted.a
  while wanted.len > 0 and times[wanted.b] > during.b:
    dec wanted.b
  if wanted.len == 0:
    return
  let (terrain, level, device) = smoothedSteps(device, ground, d, wanted)
  result.lon = onSteps(d, lon, n)[wanted]
  result.lat = onSteps(d, lat, n)[wanted]
  result.t = times[wanted]
  result.elev = newSeq[float](wanted.len)
  for k in 0 ..< wanted.len:
    result.elev[k] =
      if device[k].isNaN:
        terrain[k]
      elif terrain[k].isNaN:
        device[k]
      else:
        terrain[k] + clamp(device[k] - level[k], -detailCapM, detailCapM)

func heightsAt(
    stretch: openArray[Coord], heights: openArray[Height]
): seq[Option[float]] =
  ## The height at each position of a stretch (of the ground, or the device's altitude), by its time (none for a
  ## position without one); both are in time order.
  var j = 0
  for c in stretch:
    while j < heights.len and heights[j].t < c.t:
      inc j
    result.add(
      if j < heights.len and heights[j].t == c.t:
        some(heights[j].metres)
      else:
        none(float)
    )

proc deviceHeights(db: DbConn, id: ActivityId): seq[Height] {.raises: [StoreError].} =
  ## The device's altitude, as it recorded it (`series`), in time order.
  for (t, metres) in readSeries(db, id, rdAltitude):
    result.add (t, metres)

proc rideProfiles*(
    db: DbConn, id: ActivityId, track: Track, during = always
): Option[seq[Profile]] {.raises: [StoreError].} =
  ## The profile of each stretch of the activity (`profileOf`), whose `track` (`readTrack`) the caller has read already,
  ## in the part ridden `during` those times; none if the heights of the ground have not been stored for it (yet:
  ## `fill.nim`).
  let heights = readHeights(db, id)
  if heights.isNone:
    return none(seq[Profile])
  let recorded = deviceHeights(db, id)
  var profiles: seq[Profile]
  for stretch in track:
    profiles.add profileOf(
      stretch,
      heightsAt(stretch, recorded),
      heightsAt(stretch, heights.get),
      during = during,
    )
  some(profiles)
