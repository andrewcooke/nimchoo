## A ride's altitude: the device's and the terrain's blended (dev/terrain.md, decision 2), a complementary filter over
## distance,
##
##     altitude = smooth_σ(terrain) + clip(device − smooth_σ(device), ±detailCapM)
##
## so that above σ it follows the terrain (the level, the drift between rides) and below σ it keeps the barometer's detail
## (short ramps, the corner where a climb starts, a bridge rather than the river under it).  The detail is clipped, point by
## point (no averaging: what is under the cap is kept exactly), because a device also glitches by hundreds of metres over
## hundreds of metres (settling at switch-on, swings in mid-ride where the GPS is poor: among the tall buildings of
## Providencia and Las Condes), which σ alone lets through; a clip and not a cut, so that the line never jumps.  Where the
## device has no altitude (a ride without one) it is the terrain smoothed by σ, so every ride's altitude is of the same
## kind above σ; where the terrain has none (a void: rare, the tiles' voids are filled) it is the device's.
##
## Worked out within each stretch of riding (never across a break: importer/track.nim), over the distance along the ground
## (from the positions, as `climbs/profile` does): the values are put on even steps of `stepM` (straight lines between the
## positions that have one), smoothed by a Gaussian of `sigmaM` that ignores the steps with none (each sum divided by the
## weights of the values it had), and read back at each position.  Pure, but for `rideLayers` and `rideAltitude`, which read
## the database (`rideLayers` also gives the two the altitude is made from, for the plot to show beside it).

import std/[math, options]
import ../db/store
import ../../core/[errors, ids]
import ../fit/time
import ../geo/geo
import ../importer/[coord, track]
import ./stored

{.push raises: [].}

const
  sigmaM* = 100.0
    ## the scale (metres along the ground) above which the terrain is followed and below which the device is: dev/terrain.md
  stepM = 5.0 ## metres between the steps the smoothing works on
  reach = 3.0 ## the smoothing looks this many σ either side
  detailCapM* = 15.0
    ## the most the device's detail may add to the terrain, up or down (metres): above a real road's (a corner where the
    ## gradient changes by Δg gives about 0.4 σ Δg: 8 m for 20 %), below a glitch's (tens to hundreds).  On the author's
    ## rides whose device keeps within 30 m of the terrain's level, 99.99 % of the detail is under 9.7 m and 48 points of
    ## 3.9 million are over 15 m (measured 2026-11-30, dev/terrain.md)

func isNaN(x: float): bool =
  x != x

func distances(coords: openArray[Coord]): seq[float] =
  ## The distance along the ground to each position from the first.
  result = newSeq[float](coords.len)
  for i in 1 ..< coords.len:
    let (a, b) = (coords[i - 1], coords[i])
    result[i] = result[i - 1] + haversine(a.lon, a.lat, b.lon, b.lat)

func onSteps(d: openArray[float], v: openArray[Option[float]], n: int): seq[float] =
  ## The values at the `n` steps 0, `stepM`, 2 `stepM` ...: a straight line between two positions in a row that have one,
  ## NaN where either has none and beyond the ends.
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

func smoothed(x: openArray[float], sigma: float): seq[float] =
  ## The Gaussian of σ = `sigma` metres over the steps, leaving out the NaNs (the weights of those used make the sum); NaN where
  ## there is nothing within reach.
  let s = sigma / stepM
  let r = int(ceil(reach * s))
  var w = newSeq[float](r + 1)
  for j in 0 .. r:
    w[j] = exp(-0.5 * (float(j) / s) ^ 2)
  result = newSeq[float](x.len)
  for k in 0 ..< x.len:
    var (sum, weight) = (0.0, 0.0)
    for j in max(0, k - r) .. min(x.high, k + r):
      if not x[j].isNaN:
        sum += w[abs(j - k)] * x[j]
        weight += w[abs(j - k)]
    result[k] =
      if weight > 0:
        sum / weight
      else:
        NaN

func at(x: openArray[float], d: float): float =
  ## The smoothed values read at a distance, between the two steps round it (the nearer one where the other is NaN).
  let p = min(d / stepM, float(x.high))
  let k = min(int(floor(p)), max(0, x.high - 1))
  if k + 1 > x.high:
    return x[k]
  let u = p - float(k)
  if x[k].isNaN:
    x[k + 1]
  elif x[k + 1].isNaN:
    x[k]
  else:
    x[k] + u * (x[k + 1] - x[k])

func blendStretch*(
    coords: openArray[Coord],
    ground: openArray[Option[float]],
    cap = detailCapM,
    sigma = sigmaM,
): seq[Option[float]] =
  ## The altitude at each position of one stretch, from the device's (`coords[i].alt`) and the terrain's (`ground[i]`,
  ## the height of the ground there): the terrain smoothed, and the device's detail (the device less the device smoothed)
  ## clipped to ±`cap`.  None only where neither has one within reach.
  doAssert coords.len == ground.len,
    "a height of the ground (or none) for each position"
  if coords.len == 0:
    return
  let d = distances(coords)
  let n = int(floor(d[^1] / stepM)) + 1
  var device: seq[Option[float]]
  for c in coords:
    device.add c.alt
  let terrain = smoothed(onSteps(d, ground, n), sigma)
  let level = smoothed(onSteps(d, device, n), sigma)
  result = newSeq[Option[float]](coords.len)
  for i, c in coords:
    let t = terrain.at(d[i])
    if c.alt.isSome and t.isNaN:
      result[i] = c.alt # (a void in the terrain: the device's, as it is)
    elif c.alt.isSome:
      # (no level where the device's readings are isolated, each without a neighbour that has one: `onSteps` puts them on
      # no step, so the terrain alone)
      let l = level.at(d[i])
      let detail =
        if l.isNaN:
          0.0
        else:
          c.alt.get - l
      result[i] = some(t + clamp(detail, -cap, cap))
    elif not t.isNaN:
      result[i] = some(t)

func groundOf(
    stretch: openArray[Coord], heights: openArray[Height]
): seq[Option[float]] =
  ## The height of the ground at each position of a stretch, by its time (none for a position without one); both are in
  ## time order.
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

type Layers* = object
  ## A ride's altitude and what it is made from, each by stretch of riding (as `readTrack` gives them).
  ride*: Track
    ## the positions, with the ride's altitude in place of the device's (where there is one)
  device*, ground*: seq[seq[Height]]
    ## as they are: the device's altitude and the height of the ground, at each position that has one

proc rideLayers*(
    db: DbConn, id: ActivityId, sigma = sigmaM
): Option[Layers] {.raises: [StoreError].} =
  ## The activity's altitude and the two it is blended from; none if the heights of the ground have not been stored for
  ## it (yet: `fill.nim`).  (`sigma` other than `sigmaM` only to measure: dev/terrain.md, step 4.)
  let heights = readHeights(db, id)
  if heights.isNone:
    return none(Layers)
  var layers = Layers(ride: readTrack(db, id))
  for stretch in layers.ride.mitems:
    let ground = groundOf(stretch, heights.get)
    var device, terrain: seq[Height]
    for i, c in stretch:
      if c.alt.isSome:
        device.add (c.t, c.alt.get)
      if ground[i].isSome:
        terrain.add (c.t, ground[i].get)
    layers.device.add device
    layers.ground.add terrain
    let blended = blendStretch(stretch, ground, sigma = sigma)
    for i in 0 ..< stretch.len:
      stretch[i].alt = blended[i]
  some(layers)

proc rideAltitude*(db: DbConn, id: ActivityId): Option[Track] {.raises: [StoreError].} =
  ## The activity's positions by stretch (`readTrack`), each with the ride's altitude in place of the device's; none if
  ## the heights of the ground have not been stored for it (yet: `fill.nim`).
  let layers = rideLayers(db, id)
  if layers.isNone:
    return none(Track)
  some(layers.get.ride)
