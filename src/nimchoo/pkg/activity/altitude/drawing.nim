## The profile of a ride drawn in braille (`ui/braille`): its altitude as a line at a fixed scale (`dotM` along the
## ground and `dotHeightM` up for each dot, so a longer ride is wider and a hillier one higher; in a window that would be
## too low for it, more metres up a dot, as few as fit; and where the extent chosen would be wider than the window, smaller
## both ways, the shape the same, on the same axis), each character's dots in the colour of the gradient there, from
## the theme's scale `gradient` (−`gradientLimit` at 0, +`gradientLimit` at 1), whatever the scale; the heights of its
## top and its bottom at the left; under it its axis, a thin line in `hide`, thicker and plain over the extent chosen (a
## climb, a best time: `laidout.Picture`), then the distance every `tickM`.  A sparkline, the profile scaled into one row,
## is its headline, the part of the ride out of sight in `hide`.  Pure.

import std/[algorithm, math, options, sequtils, strutils, unicode]
import ../../../core/line
import ../../library/ui/[braille, laidout, units]

{.push raises: [].}

const
  dotM* = 250.0
    ## metres along the ground for each dot across: 500m a character, 5km (between the distances) in ten; more if the
    ## extent chosen would not fit (`Scale`)
  dotHeightM = 20 ## metres up for each dot, if it fits
  gradientLimit = 12.0
    ## the gradient (per cent) at either end of the scale: steeper is drawn as this, up or down
  gradientScale* = "gradient" ## the theme's scale the dots are coloured from
  tickM = 5000.0
    ## metres between the distances under the profile, doubled each time the scale is (so ten characters or seven)
  sparkColumns* = 40 ## the width of the sparkline, in characters
  axisRows = 2 ## the rows under the profile: its axis and the distances
  edges = 2 ## the columns that the window's marks may cover, one at each edge
  axis = "─" ## the axis, in `axisStyle`
  axisChosen = "━" ## over the extent chosen
  axisStyle = "hide"
  unseenStyle = "hide" ## the part of the sparkline that is not in sight

type Scale = object ## how large the profile is drawn
  along: float ## metres along the ground for each dot across
  up: int ## metres up for each dot
  tick: float ## metres between the distances

func zoomedOut(up, times: int): Scale =
  ## The scale smaller `times` over, by √2 each, than `dotM` along and `up` up.
  let by = pow(2.0, float(times) / 2)
  Scale(
    along: dotM * by,
    up: int(round(float(up) * by)),
    tick: tickM * float(1 shl (times div 2)),
  )

func dotsOf(elev: openArray[float], step, along: float): seq[float] =
  ## The altitude at each dot across (`along` metres apart, from the start), NaN where there is none.
  let length = step * float(elev.len - 1)
  let n = int(floor(length / along)) + 1
  for x in 0 ..< n:
    result.add elev[min(elev.high, int(round(float(x) * along / step)))]

func gradientAt(dots: openArray[float], along: float, cell: int): Option[float] =
  ## The gradient (per cent) along a character's dots: from its first to the next character's first (or the last dot).
  let a = cell * cellDots.across
  let b = min(dots.high, a + cellDots.across)
  if b <= a or dots[a].isNaN or dots[b].isNaN:
    return none(float)
  some(100.0 * (dots[b] - dots[a]) / (float(b - a) * along))

func dotAt(t: openArray[float], step, along, epoch: float): int =
  ## The dot across at the time `epoch`: the first step reached then (the last if it is later).
  let k = t.lowerBound(epoch)
  int(floor(float(min(k, t.high)) * step / along))

func cellsOf(t: openArray[float], step, along: float, e: Extent): Slice[int] =
  ## The characters across that the extent takes (one at least).
  let first = dotAt(t, step, along, e.start) div cellDots.across
  first .. max(first, dotAt(t, step, along, e.finish) div cellDots.across - 1)

func heightLabel(metres: float): Line =
  lineOf(altitude(metres))

func heights*(elev: openArray[float]): Option[Slice[float]] =
  ## The lowest and the highest altitude; none if there is none.
  let known = elev.filterIt(not it.isNaN)
  if known.len > 0:
    result = some(known.min .. known.max)

func sparkline*(elev: openArray[float], columns = sparkColumns): Line =
  ## The profile scaled into one row `columns` wide (lowest to highest), as a line.
  let known = elev.filterIt(not it.isNaN)
  if known.len == 0 or columns <= 0:
    return @[]
  let (lo, hi) = (known.min, known.max)
  let across = columns * cellDots.across
  var b = braille(across, cellDots.down)
  var prev = none(int)
  for x in 0 ..< across:
    let e = elev[int(round(float(x) / float(across - 1) * float(elev.high)))]
    if e.isNaN:
      prev = none(int)
      continue
    let y =
      if hi > lo:
        int(round((e - lo) / (hi - lo) * float(cellDots.down - 1)))
      else:
        0
    for level in min(prev.get(y), y) .. max(prev.get(y), y):
      b.dot(x, cellDots.down - 1 - level)
    prev = some(y)
  @[span(b.text[0])]

func sparkSeen(spark: Line, seen: Slice[int], columns: int): Line =
  ## The sparkline of a profile `columns` wide, the part outside the columns `seen` of it in `unseenStyle`.
  let text = spark.text
  let n = text.runeLen
  func at(column: int): int =
    int(round(float(n * column.clamp(0, columns)) / float(columns)))

  let first = min(at(seen.a), n - 1)
  let last = max(first + 1, at(seen.b + 1))
  func unseen(a, b: int): Span =
    Span(text: text.runeSubStr(a, b - a), styles: @[styleName unseenStyle])

  @[unseen(0, first), span(text.runeSubStr(first, last - first)), unseen(last, n)]

func levelOf(metres: float, dotHeight: int): int =
  ## A height, in dots.
  int(round(metres / float(dotHeight)))

func bottomOf(level: int): int =
  ## The lowest dot of the row that the height (in dots) is in.
  floorDiv(level, cellDots.down) * cellDots.down

func rowsOf(heights: Slice[float], dotHeight: int): int =
  ## The rows of the profile between the heights, a dot `dotHeight` metres.
  (levelOf(heights.b, dotHeight) - bottomOf(levelOf(heights.a, dotHeight))) div
    cellDots.down + 1

func fitting(heights: Slice[float], rows, least: int): int =
  ## The metres up for each dot: `least`, or the fewest above it that draw the profile in `rows` rows.
  result = least
  while rowsOf(heights, result) > max(1, rows):
    inc result

func drawn(levels: openArray[Option[int]], width, rows, top: int): Braille =
  ## The profile as a line of dots, joined from each dot to the next however steep; `top` the height of the top row's
  ## highest dot.
  result = braille(width, rows * cellDots.down)
  var prev = none(int)
  for x, level in levels:
    if level.isNone:
      prev = none(int)
      continue
    let y = level.get
    let p = prev.get(y)
    for dy in min(p + 1, y) .. max(p - 1, y): # (from beside the last dot to this one)
      result.dot(x, top - dy)
    prev = some(y)

func profileRow(
    canvas: Braille, r: int, dots: seq[float], along: float, lead: Line
): Line =
  ## A row of the profile after `lead` (its height, or spaces): each character in the colour of its gradient.
  result = lead
  for c in 0 ..< canvas.columns:
    if not canvas.isEmpty(r, c):
      let g = gradientAt(dots, along, c)
      let styles =
        if g.isSome:
          shaded(gradientScale, (g.get + gradientLimit) / (2 * gradientLimit))
        else:
          @[]
      result.add Span(text: canvas.cell(r, c), styles: styles)
    else:
      result.add span(" ")
  result = result.stripped

func distances(length: float, scale: Scale, gutter: int): Line =
  ## The distances under the profile, every `tick`, the last with its unit.
  result = @[span(" ".repeat(gutter))]
  var at = 0 ## the next cell free
  let ticks = int(floor(length / scale.tick))
  for k in 0 .. ticks:
    let c = int(float(k) * scale.tick / scale.along) div cellDots.across
    let figure = count(int64(round(float(k) * scale.tick / 1000)))
    let label = (if k == ticks: lineOf(Amount(figure & "km"))
    else: @[span(figure)])
    if c < at:
      continue
    result.add span(" ".repeat(c - at))
    result.add label
    at = c + label.text.runeLen
  result = result.stripped

func axisLine(columns, gutter: int, chosen: Option[Slice[int]]): Line =
  ## The axis under the profile, thicker over the characters `chosen`.
  let on = chosen.get(columns .. columns - 1)
  let last = min(on.b, columns - 1)
  func thin(n: int): Span =
    Span(text: axis.repeat(n), styles: @[styleName axisStyle])

  @[
    span(" ".repeat(gutter)),
    thin(on.a),
    span(axisChosen.repeat(last - on.a + 1)),
    thin(columns - 1 - last),
  ]

func drawnAt(
    elev, t: openArray[float],
    spark: Line,
    step: float,
    scale: Scale,
    rows: int,
    chosen: Option[Extent],
): Pictured =
  ## The profile at a scale that fits in `rows` rows, standing on its axis (blank rows above it if it is lower).
  let heights = elev.heights.get
  let dots = dotsOf(elev, step, scale.along)
  let levels = dots.mapIt(
    if it.isNaN:
      none(int)
    else:
      some(levelOf(it, scale.up))
  )
  let bottom = bottomOf(levelOf(heights.a, scale.up)) ## the lowest dot of the bottom row
  let profileRows = rowsOf(heights, scale.up)
  let columns = (dots.len + cellDots.across - 1) div cellDots.across
  let top = bottom + profileRows * cellDots.down - 1 ## the highest dot of the top row
  let canvas = drawn(levels, columns * cellDots.across, profileRows, top)
  let highest = heightLabel(float(top * scale.up))
  let lowest = heightLabel(float(bottom * scale.up))
  let gutter = max(highest.text.runeLen, lowest.text.runeLen) + 1
    ## the heights, right-aligned, and a space
  for _ in profileRows ..< rows:
    result.lines.add @[]
  for r in 0 ..< profileRows:
    let label =
      if r == 0:
        highest
      elif r == profileRows - 1:
        lowest
      else:
        @[]
    let lead =
      @[span(" ".repeat(gutter - 1 - label.text.runeLen))] & label & @[span(" ")]
    result.lines.add profileRow(canvas, r, dots, scale.along, lead)
  var cells = none(Slice[int])
  if chosen.isSome:
    let c = cellsOf(t, step, scale.along, chosen.get)
    cells = some(c)
    result.chosen = some(c.a + gutter .. c.b + gutter)
  result.headline = proc(seen: Slice[int]): Line =
    sparkSeen(spark, seen.a - gutter .. seen.b - gutter, columns)
  result.lines.add axisLine(columns, gutter, cells)
  result.lines.add distances(step * float(elev.len - 1), scale, gutter)

func sketch*(elev, t: seq[float], step: float, rows = unbounded): Picture =
  ## The profile of altitudes `elev` (metres, NaN where there is none, but one at least) at even steps of `step` metres,
  ## reached at the times `t`, in `rows` lines at most (three at least: the profile, its axis and the distances); an
  ## extent of it is from a time to a time.
  doAssert elev.len == t.len
  let heights = elev.heights.get
  let up = heights.fitting(rows - axisRows, dotHeightM)
  let profileRows = rowsOf(heights, up)
  let spark = sparkline(elev)
  result = proc(chosen: Option[Extent], columns: int): Pictured =
    var times = 0
    while true:
      var scale = zoomedOut(up, times)
      scale.up = heights.fitting(profileRows, scale.up)
        # (a low profile can lie across one row more when it is smaller)
      result = drawnAt(elev, t, spark, step, scale, profileRows, chosen)
      if result.chosen.isNone or result.chosen.get.len <= max(1, columns - edges):
        return
      inc times
