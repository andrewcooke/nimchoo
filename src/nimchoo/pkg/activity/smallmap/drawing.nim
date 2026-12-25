## A small map drawn in braille (`ui/braille`), north up, a dot as many metres up as across: a route, others behind it, and
## the names of places.  A character shows one thing: a disc (where a climb starts and
## finishes, and where the user lives), the route in `em`, else a name in `place`, else what is behind in
## `hide`.  What is behind is the roads ridden, thinned (`Ridden.thinned`): the least ridden left out until they take no
## more than `fullest` of the map, so that a city is not a tangle and nothing is missing elsewhere.  Pure.

import std/[algorithm, math, options, sequtils, stats, tables]
import ../../../core/[line, markup]
import ../../library/geo/[box, geo]
import ../../library/ui/[braille, laidout]

{.push raises: [].}

const
  fullest = 0.3 ## the most of a map's characters that the roads behind may take
  leastDotM = 1.0
    ## metres for each dot, at least (a ride that went nowhere has no size of its own)
  mostNames = 7 ## the names on a map
  disc = "●"
  homeM = 250.0 ## rides that end so near each other (metres) end at one place

type
  Point* = tuple[lon, lat: float] ## degrees

  Way* = seq[Point] ## a line on the ground

  Ends* = tuple[start, finish: Point] ## of a ride

  Area* = object ## what a map shows, and how large
    columns*, rows*: int ## characters
    flat: Projection ## round its centre
    dotM: float ## metres for each dot

  Ridden* = object ## how many rides went through each dot of a map
    area: Area
    rides: int
    counts: seq[int] ## by dot, a row after another
    last: seq[int] ## the last ride that went through each (from 1)

  Name* = object ## a place to name
    name*: string
    at*: Point

  Written = object ## a name on the map
    name: string
    row, column: int ## where it starts

func areaRound*(ways: seq[Way], times: float, columns, rows: int): Area =
  ## A map of `columns` by `rows` characters with the ways in the middle, `times` as large as they are.
  doAssert columns > 0 and rows > 0
  var b = Box(minX: Inf, minY: Inf, maxX: -Inf, maxY: -Inf)
  for w in ways:
    for p in w:
      b.minX = min(b.minX, p.lon)
      b.maxX = max(b.maxX, p.lon)
      b.minY = min(b.minY, p.lat)
      b.maxY = max(b.maxY, p.lat)
  doAssert b.minX <= b.maxX, "a map of something"
  let flat = projection((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2)
  let corner = flat.project(b.maxX, b.maxY) # (half the size, from the centre)
  func dotM(half: float, dots: int): float =
    2 * half * times / float(dots)

  Area(
    columns: columns,
    rows: rows,
    flat: flat,
    dotM: max(
      leastDotM,
      max(
        dotM(corner.x, columns * cellDots.across), dotM(corner.y, rows * cellDots.down)
      ),
    ),
  )

func box*(a: Area): Box =
  ## What the map shows, in degrees.
  let x = float(a.columns * cellDots.across) / 2 * a.dotM
  let y = float(a.rows * cellDots.down) / 2 * a.dotM
  let (west, south) = a.flat.unproject(XY(x: -x, y: -y))
  let (east, north) = a.flat.unproject(XY(x: x, y: y))
  Box(minX: west, minY: south, maxX: east, maxY: north)

func canvas(a: Area): Braille =
  braille(a.columns * cellDots.across, a.rows * cellDots.down)

func dotOf(a: Area, p: Point): XY =
  ## Where the point is on the map, in dots from its top left.
  let at = a.flat.project(p.lon, p.lat)
  XY(
    x: at.x / a.dotM + float(a.columns * cellDots.across) / 2,
    y: float(a.rows * cellDots.down) / 2 - at.y / a.dotM,
  )

iterator dots(a: Area, w: Way): tuple[x, y: int] =
  ## The dots of the map that the way goes through, in its order (one may come again).
  let (width, height) =
    (float(a.columns * cellDots.across), float(a.rows * cellDots.down))
  var p: XY
  for i, point in w:
    let q = a.dotOf(point)
    if i == 0:
      p = q
    let outside =
      max(p.x, q.x) < 0 or min(p.x, q.x) >= width or max(p.y, q.y) < 0 or
      min(p.y, q.y) >= height
    if not outside:
      let steps = max(1, int(ceil(max(abs(q.x - p.x), abs(q.y - p.y)))))
      for k in (if i == 0: 0 else: 1) .. steps:
        let part = float(k) / float(steps)
        let x = p.x + (q.x - p.x) * part
        let y = p.y + (q.y - p.y) * part
        if x >= 0 and x < width and y >= 0 and y < height:
          yield (int(x), int(y))
    p = q

func ridden*(a: Area): Ridden =
  ## The map with no ride yet.
  let dots = a.columns * cellDots.across * a.rows * cellDots.down
  Ridden(area: a, counts: newSeq[int](dots), last: newSeq[int](dots))

func add*(r: var Ridden, ways: seq[Way]) =
  ## A ride (its stretches), counted once in each dot it went through.
  inc r.rides
  for w in ways:
    for d in r.area.dots(w):
      let k = d.y * r.area.columns * cellDots.across + d.x
      if r.last[k] != r.rides:
        r.last[k] = r.rides
        inc r.counts[k]

func thinned(r: Ridden): Braille =
  ## The roads that at least so many rides went along: the fewest rides (one, if they fit) with which they take no more
  ## than `fullest` of the map's characters.
  let across = r.area.columns * cellDots.across
  var most = newSeq[int](r.area.columns * r.area.rows)
    # (of each character, the rides through its most ridden dot)
  for k, n in r.counts:
    let cell =
      (k div across) div cellDots.down * r.area.columns +
      (k mod across) div cellDots.across
    most[cell] = max(most[cell], n)
  most.sort(Descending)
  let least = min(most[0], most[int(fullest * float(most.len))] + 1)
    # (the most ridden always, even if they alone take more)
  result = r.area.canvas
  for k, n in r.counts:
    if n >= least:
      result.dot(k mod across, k div across)

func drawn(a: Area, ways: seq[Way]): Braille =
  result = a.canvas
  for w in ways:
    for d in a.dots(w):
      result.dot(d.x, d.y)

func homesOf*(rides: seq[Ends]): seq[Point] =
  ## The places the user rides from and back to (where they live, or stay): the middle of the ends of rides within `homeM`
  ## of the end with the most round it, then the same of the rest, while there is more than one; and more than one ride
  ## starts there too.  The ends say where, as a ride may start late, some way down the road, while the device looks for its
  ## satellites: the more rides, the more such starts together, and no ride ends there.
  if rides.len == 0:
    return
  let flat = projection(rides[0].finish.lon, rides[0].finish.lat)
  let starts = rides.mapIt(flat.project(it.start.lon, it.start.lat))
  var left = rides.mapIt(flat.project(it.finish.lon, it.finish.lat))
  while true:
    var most: seq[XY]
    for e in left:
      let near = left.filterIt(dist(it, e) <= homeM)
      if near.len > most.len:
        most = near
    if most.len < 2:
      return
    left = left.filterIt(it notin most)
    let middle = XY(x: most.mapIt(it.x).mean, y: most.mapIt(it.y).mean)
    if starts.countIt(dist(it, middle) <= homeM) >= 2:
      result.add flat.unproject(middle)

func cellOf(a: Area, p: Point): Option[tuple[row, column: int]] =
  ## The character the point is in; none: it is off the map.
  let at = a.dotOf(p)
  let row = int(floor(at.y / float(cellDots.down)))
  let column = int(floor(at.x / float(cellDots.across)))
  if row in 0 ..< a.rows and column in 0 ..< a.columns:
    result = some((row, column))

func onRoute(homes: seq[Point], route: seq[Way]): seq[Point] =
  ## Of the homes that the route comes within `homeM` of, where on it: its point nearest to each.
  let points = route.concat
  for h in homes:
    let flat = projection(h.lon, h.lat)
    let far = points.mapIt(dist(flat.project(it.lon, it.lat), XY(x: 0, y: 0)))
    let nearest = far.minIndex
    if far[nearest] <= homeM:
      result.add points[nearest]

func written(a: Area, names: seq[Name], route: Braille): seq[Written] =
  ## The names that have room on the map, those first given first, each once: centred on its place, else after it or
  ## before it, on its row, or the one under it or over it; a space round it, and none over the route or another.
  var taken = newSeqWith(a.rows, newSeq[bool](a.columns))
  for n in names:
    if result.len == mostNames:
      return
    let wide = plain(n.name).width
    let cell = a.cellOf(n.at)
    if cell.isNone or wide > a.columns or result.anyIt(it.name == n.name):
      continue
    let (row, column) = cell.get
    block placed:
      for start in [column - wide div 2, column + 2, column - wide - 1]:
        let first = clamp(start, 0, a.columns - wide)
        let around = max(0, first - 1) .. min(a.columns - 1, first + wide)
        for r in [row, row + 1, row - 1]:
          if r in 0 ..< a.rows and
              around.allIt(not taken[r][it] and route.isEmpty(r, it)):
            for c in around:
              taken[r][c] = true
            result.add Written(name: n.name, row: r, column: first)
            break placed

func drawnColumns(b: Braille): Option[Slice[int]] =
  ## The columns, from the first to the last, with a dot.
  for c in 0 ..< b.columns:
    if toSeq(0 ..< b.rows).anyIt(not b.isEmpty(it, c)):
      result = some(result.get(c .. c).a .. c)

func mapOf*(
    a: Area,
    route: seq[Way],
    names: seq[Name],
    behind = none(Ridden),
    part: seq[Way] = @[],
    homes: seq[Point] = @[],
    ended = false,
): Pictured =
  ## The map, each line as wide as it: the route over the roads `behind` it, and the names; with a `part` of the route (on
  ## the map), that is what is in `em`, and the rest is as what is behind.  Over them are discs: the `homes` that are on the route, and the start
  ## and the finish of the part, or if it is `ended` of the route (the start on top, if they are in one place).
  let whole = a.drawn(route)
  let chosen = a.drawn(part)
  result.chosen = chosen.drawnColumns
  let bright = (if result.chosen.isSome: chosen else: whole)
  let dim =
    if result.chosen.isSome:
      whole
    elif behind.isSome:
      behind.get.thinned
    else:
      a.canvas
  let names = a.written(names, whole)
  var discs: Table[tuple[row, column: int], Line]
  func mark(p: Point, l: Line) =
    let cell = a.cellOf(p)
    if cell.isSome:
      discs[cell.get] = l

  for h in homes.onRoute(route):
    mark(h, ~"<home {disc}>")
  let marked =
    if result.chosen.isSome:
      part
    elif ended:
      route
    else:
      @[]
  if marked.len > 0:
    mark(marked[^1][^1], ~"<finish {disc}>")
    mark(marked[0][0], ~"<start {disc}>")
  for r in 0 ..< a.rows:
    var line: Line
    var c = 0
    while c < a.columns:
      let here = names.filterIt(it.row == r and it.column == c)
      if here.len > 0:
        line.add ~"<place {here[0].name}>"
        c += plain(here[0].name).width
        continue
      line.add(
        if (r, c) in discs:
          discs.getOrDefault((r, c))
        elif not bright.isEmpty(r, c):
          ~"<em {bright.cell(r, c)}>"
        elif not dim.isEmpty(r, c):
          ~"<hide {dim.cell(r, c)}>"
        else:
          ~" "
      )
      inc c
    result.lines.add line.joined
