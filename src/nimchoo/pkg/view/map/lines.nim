## What the page of the map is made of: the values of the activities along their distance, which its plots draw, a line
## an activity; their positions, which are the routes on it; and the climbs and segments selected.  Contributed by the
## packages that know them (`map/lines`, `LineKind`), the values as readings at instants (the heart rate, the altitude
## ...), which the distance puts at places.  The map is a view: it says here what it needs, and nothing of who gives it.
##
## The values are given to the page at even steps of distance (`sampled`), each the mean of the readings nearest it, so
## that a line is as long as its ride and not as its time, and the lines of many rides are not more than a page can
## draw (`stepsFor`).  The positions are the corners of the path, simplified, each with its distance (`corners`), from
## which the page finds, without asking again, where a thing is at a distance and at what distances it passes a place.
## Pure, but for the point.

import std/[json, math, options, strutils, tables]
import ../../../core/[errors, extension, line]
import ../../library/geo/geo
import ../../library/ride/coord
import ../../spine/user/session

{.push raises: [].}

type
  LinePoint* = tuple[t: int64, value: float]
    ## an instant (Unix seconds) and a value; NaN: none (a break)

  MakeLine* =
    proc(st: Session, thing: int64): seq[LinePoint] {.nimcall, raises: [StoreError].}
    ## The values of one thing, in time order, from the data as they are now; none if it has none.

  MakePath* =
    proc(st: Session, thing: int64): seq[seq[Coord]] {.nimcall, raises: [StoreError].}
    ## The positions of one thing in time order, in pieces: from one to the next it was not recorded, or carried.

  GateLine* = array[2, tuple[lon, lat: float]]
    ## a line across the road, at the start or the finish of a place

  Stretch* = object ## the part of a thing that was on a place
    thing*: int64
    start*, finish*: float ## the instants it came to it and left it

  Place* = object ## a place with a name (a climb), and where the things were on it
    id*: int64
    kind*, name*: string ## "climbs", and which
    gates*: seq[GateLine] ## its start and its finish; none if it has none
    stretches*: seq[Stretch]

  MakePlaces* =
    proc(st: Session, things: seq[int64]): seq[Place] {.nimcall, raises: [StoreError].}
    ## The places selected that any of the things was on.

  FileText* = object ## All of a file, and what is said of it.
    text*: string
    warnings*: seq[Line] ## said to the user, a line each ("1 of the 3 has no route")

  MakeRoutes* =
    proc(st: Session, things: seq[int64]): FileText {.nimcall, raises: [StoreError].}
    ## The routes for other programs: a GeoJSON FeatureCollection.

  LineKind* = enum
    lnValue ## a value, to plot
    lnDistance ## the distance in km, which the values are plotted along
    lnPath ## the positions
    lnPlaces ## the places selected, and where they were on them
    lnRoutes ## the routes, for `--file`

  MapLine* = object
    tables*: seq[string]
      ## the tables it reads, whose work (`upkeep/tasks`) is brought up to date first
    name*: string ## what the page fetches it by, and a value is chosen by ("heartrate")
    case kind*: LineKind
    of lnValue:
      title*: string ## what the page lists it as ("heart rate")
      summary*: Line ## one line, markup (`~"..."`)
      unit*: string ## of its values; "s" is written as a time
      shown*: bool ## one of those plotted until others are chosen
      fromPlace*: bool
        ## it only grows (the time): where the things are compared at a place, drawn from its value there
      make*: MakeLine
    of lnDistance:
      along*: MakeLine
    of lnPath:
      path*: MakePath
    of lnPlaces:
      places*: MakePlaces
    of lnRoutes:
      routes*: MakeRoutes

const mapLinePoint* = extensionPoint(MapLine, "map/lines")
  ## What the packages that know the activities offer the map.

const
  mappedSubject* = "activities"
    ## the subject the map is of (`subject/subjects`): its things are those selected
  pathName* = "path" ## the name of the positions (the page asks for it)
  placesName* = "places" ## the name of the places selected, likewise
  selectionName* = "selection"
    ## the name of what says whether the selection is another (`command.selectionMark`), likewise
  timeName* = "elapsed"
    ## the name of the time since a thing started, a value there always is (the plots may be along it)
  finestKm* = 0.01 ## the finest step, about what is ridden between two readings
  mostValues* = 400_000
    ## of all the lines together, about 2MB: with more the step is wider
  widestGapKm = 0.1 ## a gap no wider than this is drawn across
  cornerM = 3.0 ## how far, in metres, a simplified path may be from the positions

type Along = object ## the distances of a thing, read at instants in time order
  points: seq[LinePoint]
  k: int
    ## the last point at or before the instant read (instants read in order are found at once)

func at(a: var Along, t: float): Option[float] =
  ## The distance at an instant, between the two readings either side; none before the first and after the last.
  if a.points.len == 0 or t < float(a.points[0].t) or t > float(a.points[^1].t):
    return
  if float(a.points[a.k].t) > t:
    a.k = 0
  while a.k + 1 < a.points.len and float(a.points[a.k + 1].t) <= t:
    inc a.k
  var d = a.points[a.k].value
  if a.k + 1 < a.points.len:
    let next = a.points[a.k + 1]
    d +=
      (next.value - d) * (t - float(a.points[a.k].t)) / float(next.t - a.points[a.k].t)
  if not d.isNaN:
    result = some(d)

func sampled*(along, values: openArray[LinePoint]): seq[float] =
  ## The values at every `finestKm` of the distance `along` (from 0 to its end): each the mean of those nearest it, or
  ## between its neighbours if they are near (`widestGapKm`), else NaN.  A value before the first distance or after the
  ## last is left out.
  if along.len == 0:
    return
  let steps = max(0, int(round(along[^1].value / finestKm)))
  var sums = newSeq[float](steps + 1)
  var counts = newSeq[int](steps + 1)
  var distance = Along(points: @along)
  for (t, v) in values:
    if v.isNaN:
      continue
    let d = distance.at(float(t))
    if d.isNone:
      continue
    let at = clamp(int(round(d.get / finestKm)), 0, steps)
    sums[at] += v
    inc counts[at]
  var last = -1 # the last step with a value
  for i in 0 .. steps:
    if counts[i] == 0:
      result.add NaN
      continue
    result.add sums[i] / float(counts[i])
    if last >= 0 and i - last > 1 and float(i - last) * finestKm <= widestGapKm:
      for j in last + 1 ..< i:
        result[j] =
          result[last] + (result[i] - result[last]) * float(j - last) / float(i - last)
    last = i

func corners*(along: openArray[LinePoint], path: seq[seq[Coord]]): string =
  ## The path as text: the distance (km, to a metre), the latitude and the longitude of each corner, all joined by
  ## commas; between two pieces, three empty.  Positions before the first distance or after the last are left out.
  var distance = Along(points: @along)
  for piece in path:
    var places: seq[tuple[km: float, c: Coord]]
    for c in piece:
      let d = distance.at(float(c.t))
      if d.isSome:
        places.add (d.get, c)
    if places.len == 0:
      continue
    let flat = projection(places[0].c.lon, places[0].c.lat)
    var xy: seq[XY]
    for p in places:
      xy.add flat.project(p.c.lon, p.c.lat)
    if result.len > 0:
      result.add ",,,"
    for i in simplified(xy, cornerM):
      let (km, c) = places[i]
      if result.len > 0:
        result.add ","
      result.add formatFloat(km, ffDecimal, 3) & "," & formatFloat(c.lat, ffDecimal, 5) &
        "," & formatFloat(c.lon, ffDecimal, 5)

func gatesJson*(gates: openArray[GateLine]): JsonNode =
  ## Each line as its two ends, `[lon, lat]`.
  result = newJArray()
  for gate in gates:
    let line = newJArray()
    for p in gate:
      line.add %[round(p.lon, 6), round(p.lat, 6)]
    result.add line

func placesJson*(
    places: openArray[Place], along: Table[int64, seq[LinePoint]]
): string =
  ## An array of the places: `id` (text), `kind`, `name`, `gates` (`gatesJson`) and `on`, a `[thing, from, to]` for each
  ## stretch, with the distances (km, to a metre) from which to which it is.  A stretch that is not within the distances
  ## of its thing (`along`) is left out, and so is a place with none.
  var distances: Table[int64, Along]
  for thing, points in along:
    distances[thing] = Along(points: points)
  let list = newJArray()
  for p in places:
    let on = newJArray()
    for s in p.stretches:
      distances.withValue(s.thing, distance):
        let ends = [distance[].at(s.start), distance[].at(s.finish)]
        if ends[0].isSome and ends[1].isSome:
          on.add %*[s.thing, round(ends[0].get, 3), round(ends[1].get, 3)]
    if on.len > 0:
      list.add %*{
        "id": $p.id,
        "kind": p.kind,
        "name": p.name,
        "gates": gatesJson(p.gates),
        "on": on,
      }
  $list

func coarsened*(values: openArray[float], times: int): seq[float] =
  ## The values at steps `times` as wide: each the mean of those nearest it (NaN if there are none).
  if times == 1:
    return @values
  for at in countup(0, values.high, times):
    var sum = 0.0
    var n = 0
    for i in max(0, at - times div 2) .. min(values.high, at + times div 2):
      if not values[i].isNaN:
        sum += values[i]
        inc n
    result.add (if n == 0: NaN else: sum / float(n))

func stepsFor*(values: int): int =
  ## How many times wider than the finest the step is for so many values (1, 2, 5, 10, 20 ...), to be no more than
  ## `mostValues`.
  result = 1
  while values div result > mostValues:
    for (from10, to10) in [(1, 2), (2, 5), (5, 10)]:
      let power = 10 ^ int(log10(float(result)) + 1e-9)
      if result div power == from10:
        result = to10 * power
        break

func numberText(v: float): string =
  ## To a tenth, "" for none: "143", "7.5".
  if v.isNaN:
    return ""
  result = formatFloat(v, ffDecimal, 1)
  result.removeSuffix(".0")

func linesCsv*(lines: openArray[(int64, seq[float])]): string =
  ## A row a thing: its number, then its value at each step (empty: none).  The first row is the distances, in km.  The
  ## lines are at the finest step; those written may be at a wider (`stepsFor`).
  var total, longest = 0
  for (_, values) in lines:
    total += values.len
  let times = stepsFor(total)
  var rows: string
  for (id, values) in lines:
    let shown = values.coarsened(times)
    longest = max(longest, shown.len)
    rows.add $id
    for v in shown:
      rows.add ","
      rows.add numberText(v)
    rows.add "\n"
  result = "thing"
  for i in 0 ..< longest:
    result.add "," & formatFloat(float(i * times) * finestKm, ffDecimal, 2)
  result.add "\n" & rows
