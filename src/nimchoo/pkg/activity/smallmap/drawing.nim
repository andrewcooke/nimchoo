## A small map drawn in braille (`ui/braille`), north up, a dot as many metres up as across, in layers: the names of places
## (`place`) and the roads ridden, which are the same whatever the cursor is on (`Backdrop`); over the roads a ride, in
## `hide`; and over that what the map is of, or the part of it that the cursor's row is about, in `em` (`Bright`), with a
## disc where it starts and where it finishes.  A character shows one thing: a disc, what is bright, else a name, the ride,
## or the roads.  The roads are in `hide`, but in `ctxt`, fainter, under a ride.  They are thinned (`Ridden.thinned`): the
## least ridden left out until they take no more than `fullest` of the map, so that a city is not a tangle and nothing is
## missing elsewhere.  Pure.

import std/[algorithm, math, options, sequtils, tables]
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

type
  Point* = tuple[lon, lat: float] ## degrees

  Way* = seq[Point] ## a line on the ground

  Area* = object ## what a map shows, and how large
    columns*, rows*: int ## characters
    flat: Projection ## round its centre
    dotM: float ## metres for each dot

  Ridden = object ## how many rides went through each dot of a map
    area: Area
    rides: int
    counts: seq[int] ## by dot, a row after another
    last: seq[int] ## the last ride that went through each (from 1)

  Name* = object ## a place to name
    name*: string
    at*: Point

  Timed* = seq[tuple[at: Point, t: float]]
    ## a stretch of a ride: where it was, and when (Unix seconds), in order

  Bright* = object ## what stands out
    dots: Braille
    styles: seq[StyleName]
    ends: seq[Way] ## what the discs are at the two ends of

  Written = object ## a name on the map
    name: string
    row, column: int ## where it starts

  Backdrop* = object ## what is on a map whatever the cursor is on
    area: Area
    names: seq[Written]
    roads: Braille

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

func ridden(a: Area): Ridden =
  ## The map with no ride yet.
  let dots = a.columns * cellDots.across * a.rows * cellDots.down
  Ridden(area: a, counts: newSeq[int](dots), last: newSeq[int](dots))

func add(r: var Ridden, ways: seq[Way]) =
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
  let least = max(1, min(most[0], most[int(fullest * float(most.len))] + 1))
    # (the most ridden always, even if they alone take more; none, if there are none)
  result = r.area.canvas
  for k, n in r.counts:
    if n >= least:
      result.dot(k mod across, k div across)

func drawn(a: Area, ways: seq[Way]): Braille =
  result = a.canvas
  for w in ways:
    for d in a.dots(w):
      result.dot(d.x, d.y)

func cellOf(a: Area, p: Point): Option[tuple[row, column: int]] =
  ## The character the point is in; none: it is off the map.
  let at = a.dotOf(p)
  let row = int(floor(at.y / float(cellDots.down)))
  let column = int(floor(at.x / float(cellDots.across)))
  if row in 0 ..< a.rows and column in 0 ..< a.columns:
    result = some((row, column))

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

func brightOf*(a: Area, ways: seq[Way]): Bright =
  ## The ways in `em`, with the discs at their ends.
  Bright(dots: a.drawn(ways), styles: @[styleName"em"], ends: ways)

func partOf*(a: Area, part: seq[Way]): Option[Bright] =
  ## A part of a ride, bright; none: it is not on the map.
  let b = a.brightOf(part)
  if b.dots.drawnColumns.isSome:
    result = some(b)

func bandOf*(a: Area, ride: seq[Timed], chosen: About): Bright =
  ## The characters of the route in which the ride was mostly in the band chosen (`about.mostIn`; there may be none), in
  ## its colour, with the discs at the ends of the ride, as it is in many pieces.
  type Cell = tuple[row, column: int]
  func cellAt(d: tuple[x, y: int]): Cell =
    (d.y div cellDots.down, d.x div cellDots.across)

  var pieces: seq[tuple[cell: Cell, extent: Extent]]
  for s in ride:
    for i in 1 ..< s.len:
      # (the time between two positions shared by the dots between them)
      let dots = toSeq(a.dots(@[s[i - 1].at, s[i].at]))
      let each = (s[i].t - s[i - 1].t) / float(dots.len)
      for k, d in dots:
        let start = s[i - 1].t + float(k) * each
        pieces.add (d.cellAt, Extent(start: start, finish: start + each))
  let most = chosen.bands.mostIn(pieces)
  result =
    Bright(dots: a.canvas, styles: chosen.styles, ends: ride.mapIt(it.mapIt(it.at)))
  for w in result.ends:
    for d in a.dots(w):
      if most.getOrDefault(d.cellAt, -1) == chosen.band:
        result.dots.dot(d.x, d.y)

func backdrop*(
    a: Area, names: seq[Name], clear: seq[Way], rides: seq[seq[Way]]
): Backdrop =
  ## The names that there is room for, none over the ways `clear`, and the roads of the rides (each its stretches).
  var ridden = a.ridden
  for ways in rides:
    ridden.add ways
  Backdrop(area: a, names: a.written(names, a.drawn(clear)), roads: ridden.thinned)

func mapOf*(b: Backdrop, shown: Bright, ride: seq[Way] = @[]): Pictured =
  ## The map, each line as wide as it: over the backdrop what is `shown`, and between them the `ride` it is of, if it is
  ## the cursor's row that chose it.  Where the start and the finish are in one place, the start is on top.
  let a = b.area
  if ride.len > 0:
    result.chosen = some(shown.dots.drawnColumns.get(0 .. a.columns - 1))
  let whole = a.drawn(ride)
  let roads = (if ride.len > 0: styleName"ctxt" else: styleName"hide")
  var discs: Table[tuple[row, column: int], Line]
  func mark(p: Point, l: Line) =
    let cell = a.cellOf(p)
    if cell.isSome:
      discs[cell.get] = l

  mark(shown.ends[^1][^1], ~"<finish {disc}>")
  mark(shown.ends[0][0], ~"<start {disc}>")
  for r in 0 ..< a.rows:
    var line: Line
    var c = 0
    while c < a.columns:
      let here = b.names.filterIt(it.row == r and it.column == c)
      if here.len > 0:
        line.add ~"<place {here[0].name}>"
        c += plain(here[0].name).width
        continue
      line.add(
        if (r, c) in discs:
          discs.getOrDefault((r, c))
        elif not shown.dots.isEmpty(r, c):
          @[Span(text: shown.dots.cell(r, c), styles: shown.styles)]
        elif not whole.isEmpty(r, c):
          ~"<hide {whole.cell(r, c)}>"
        elif not b.roads.isEmpty(r, c):
          @[Span(text: b.roads.cell(r, c), styles: @[roads])]
        else:
          ~" "
      )
      inc c
    result.lines.add line.joined
