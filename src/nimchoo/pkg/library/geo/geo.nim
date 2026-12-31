## Flat geometry for rides, in metres.  Positions come as longitude and latitude in degrees; for
## the distances and crossings here they are projected onto a flat plane round a reference point
## (good to a fraction of a percent over the tens of kilometres of a ride, and the same projection
## is used for everything that is compared).  Pure.

import std/[math, options, tables]

import ./position

{.push raises: [].}

const
  earthRadius* = 6_371_008.8 ## metres
  metresPerDegree* = earthRadius * PI / 180.0
    ## how far a degree of latitude is (and of longitude at the equator): the one figure for turning metres into degrees

type
  XY* = object
    x*, y*: float ## metres east and north of the reference point

  Projection* = object
    lon0, lat0: float
    kx, ky: float ## metres per degree of longitude and latitude

func projection*(lon0, lat0: float): Projection =
  ## A flat map of the neighbourhood of a point (metres east and north of it).
  Projection(
    lon0: lon0,
    lat0: lat0,
    kx: metresPerDegree * cos(degToRad(lat0)),
    ky: metresPerDegree,
  )

func project*(p: Projection, lon, lat: float): XY =
  ## The position in metres from the projection's origin.
  XY(x: (lon - p.lon0) * p.kx, y: (lat - p.lat0) * p.ky)

func unproject*(p: Projection, xy: XY): Position =
  ## The longitude and latitude (degrees) of a position in metres.
  (p.lon0 + xy.x / p.kx, p.lat0 + xy.y / p.ky)

func haversine*(lon1, lat1, lon2, lat2: float): float =
  ## The distance in metres over the ground between two positions.
  let p1 = degToRad(lat1)
  let p2 = degToRad(lat2)
  let dp = p2 - p1
  let dl = degToRad(lon2 - lon1)
  let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
  2 * earthRadius * arcsin(min(1.0, sqrt(a)))

func dist*(a, b: XY): float =
  ## The distance in metres between two flat positions.
  hypot(b.x - a.x, b.y - a.y)

func pointSegmentDistance*(p, a, b: XY): float =
  ## The distance from `p` to the segment `ab`.
  let dx = b.x - a.x
  let dy = b.y - a.y
  let len2 = dx * dx + dy * dy
  if len2 == 0:
    return dist(p, a)
  let u = max(0.0, min(1.0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
  dist(p, XY(x: a.x + u * dx, y: a.y + u * dy))

func pointLineDistance*(p: XY, line: openArray[XY]): float =
  ## The distance from `p` to the nearest point of the polyline (to the point if it has only one).
  if line.len == 0:
    return Inf
  if line.len == 1:
    return dist(p, line[0])
  result = Inf
  for i in 0 ..< line.high:
    result = min(result, pointSegmentDistance(p, line[i], line[i + 1]))

func locate*(p: XY, line: openArray[XY]): tuple[distance, along: float] =
  ## Where `p` falls on the polyline: how far it is from its nearest point, and how far along the line that point is.
  result = (Inf, 0.0)
  var before = 0.0
  for i in 0 ..< line.high:
    let (a, b) = (line[i], line[i + 1])
    let dx = b.x - a.x
    let dy = b.y - a.y
    let len2 = dx * dx + dy * dy
    let u =
      if len2 == 0:
        0.0
      else:
        max(0.0, min(1.0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
    let d = dist(p, XY(x: a.x + u * dx, y: a.y + u * dy))
    if d < result.distance:
      result = (d, before + u * sqrt(len2))
    before += sqrt(len2)

type RouteGrid* = object
  ## A polyline cut into a grid, to ask how far points are from it without measuring to every segment: each segment is
  ## kept in every cell its bounding box touches.
  cellM: float
  line: seq[XY]
  cells: Table[(int, int), seq[int]]
    ## the segments (by the index of their first point) in each cell

func cellOf(g: RouteGrid, v: float): int =
  int(floor(v / g.cellM))

func newRouteGrid*(line: openArray[XY], cellM: float): RouteGrid =
  ## The grid of the polyline, in cells `cellM` metres square (the radius to be asked about should be about the size of
  ## a cell or less: a bigger radius still gives the right answers, but looks in more cells).
  result =
    RouteGrid(cellM: cellM, line: @line, cells: initTable[(int, int), seq[int]]())
  if line.len == 0:
    return
  for i in 0 ..< max(1, line.high):
    let a = line[i]
    let b = line[min(i + 1, line.high)]
    for cx in result.cellOf(min(a.x, b.x)) .. result.cellOf(max(a.x, b.x)):
      for cy in result.cellOf(min(a.y, b.y)) .. result.cellOf(max(a.y, b.y)):
        result.cells.mgetOrPut((cx, cy), @[]).add i

func distanceWithin*(g: RouteGrid, p: XY, radiusM: float): Option[float] =
  ## The distance from `p` to the nearest point of the polyline, if that is at most `radiusM` (the same as
  ## `pointLineDistance`, which it replaces when only the near points matter); none if it is farther.
  if g.line.len == 0:
    return
  var best = Inf
  for cx in g.cellOf(p.x - radiusM) .. g.cellOf(p.x + radiusM):
    for cy in g.cellOf(p.y - radiusM) .. g.cellOf(p.y + radiusM):
      g.cells.withValue((cx, cy), segments):
        for i in segments:
          best = min(
            best, pointSegmentDistance(p, g.line[i], g.line[min(i + 1, g.line.high)])
          )
  if best <= radiusM:
    some(best)
  else:
    none(float)

func simplified*(line: openArray[XY], tolerance: float): seq[int] =
  ## The points of a line to keep, in order (the first and the last among them), so that no other is further than
  ## `tolerance` from the line through them (Douglas-Peucker).
  if line.len == 0:
    return
  var keep = newSeq[bool](line.len)
  keep[0] = true
  keep[^1] = true
  var spans = @[(0, line.high)]
  while spans.len > 0:
    let (a, b) = spans.pop
    var (far, furthest) = (-1, tolerance)
    for i in a + 1 ..< b:
      let d = pointSegmentDistance(line[i], line[a], line[b])
      if d > furthest:
        (far, furthest) = (i, d)
    if far >= 0:
      keep[far] = true
      spans.add (a, far)
      spans.add (far, b)
  for i, kept in keep:
    if kept:
      result.add i

func length*(line: openArray[XY]): float =
  ## The length of a line in metres.
  for i in 0 ..< line.high:
    result += dist(line[i], line[i + 1])

func meet*(a1, a2, b1, b2: XY): Option[tuple[ta, tb: float]] =
  ## Where the lines through `a1 a2` and `b1 b2` meet: the fraction of the way along each (0 at the first point, 1 at
  ## the second, and beyond them outside 0 to 1: how near an end is near enough is the caller's to say).  None if they
  ## are parallel.
  let rx = a2.x - a1.x
  let ry = a2.y - a1.y
  let sx = b2.x - b1.x
  let sy = b2.y - b1.y
  let denom = rx * sy - ry * sx
  if denom == 0:
    return none((float, float))
  let qx = b1.x - a1.x
  let qy = b1.y - a1.y
  some(((qx * sy - qy * sx) / denom, (qx * ry - qy * rx) / denom))

func along*(line: openArray[XY], step: float): seq[XY] =
  ## Points every `step` metres along the polyline, from its start, and its last point.
  if line.len == 0:
    return
  result.add line[0]
  var carried = 0.0 # how far the last point added is back along the current segment
  for i in 0 ..< line.high:
    let segment = dist(line[i], line[i + 1])
    if segment == 0:
      continue
    var at = step - carried # distance along this segment of the next point
    while at <= segment:
      let u = at / segment
      result.add XY(
        x: line[i].x + u * (line[i + 1].x - line[i].x),
        y: line[i].y + u * (line[i + 1].y - line[i].y),
      )
      at += step
    carried = segment - (at - step)
  if dist(result[^1], line[^1]) > 0:
    result.add line[^1]
