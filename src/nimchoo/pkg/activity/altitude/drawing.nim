## The profile of a ride drawn in braille (`ui/braille`): its altitude as a line at a fixed scale (`dotM` along the
## ground and `dotHeightM` up for each dot, so a longer ride is wider and a hillier one higher), each character's dots in
## the colour of the gradient there, from the theme's scale `gradient` (−`gradientLimit` at 0, +`gradientLimit` at 1);
## the heights of its top and its bottom at the left, the distance under it every `tickM`; and the marks
## (`marks.nim`, in `hide`): those above as a thin line over the stretch with the number at its end, each as low as it goes
## without meeting the profile or another (the shortest first, so a climb within a climb is under it), and those below on
## rows under the distances, each on the first it fits (in the order they start: as few rows as the most that overlap).
## A sparkline, the profile scaled into one row, is its headline.  Pure.

import std/[algorithm, math, options, sequtils, strutils, unicode]
import ../../../core/line
import ../../library/ui/[braille, units]
import ./marks

{.push raises: [].}

const
  dotM* = 250.0
    ## metres along the ground for each dot across: 500m a character, 5km (between the distances) in ten
  dotHeightM = 20.0 ## metres up for each dot
  gradientLimit = 12.0
    ## the gradient (per cent) at either end of the scale: steeper is drawn as this, up or down
  gradientScale* = "gradient" ## the theme's scale the dots are coloured from
  tickM = 5000.0 ## metres between the distances under the profile
  sparkColumns* = 40 ## the width of the sparkline, in characters
  markLine = "⠒" ## the line of a mark: the lightest that is continuous
  markStyle = "hide" ## of a mark, its line and number: behind the profile

type
  Sketch* = object ## the profile, drawn
    lines*: seq[Line]
    sparkline*: Line
    lowest*, highest*: float ## metres

  Placed = object ## a mark on its row: the cells of its line, then of its number
    first, last: int ## its cells, the number's included
    row: int
      ## from the bottom of the profile (above) or the top of the rows under the distances (below)
    number: string

func dotsOf(elev: openArray[float], step: float): seq[float] =
  ## The altitude at each dot across (`dotM` apart, from the start), NaN where there is none.
  let length = step * float(elev.len - 1)
  let n = int(floor(length / dotM)) + 1
  for x in 0 ..< n:
    result.add elev[min(elev.high, int(round(float(x) * dotM / step)))]

func gradientAt(dots: openArray[float], cell: int): Option[float] =
  ## The gradient (per cent) along a character's dots: from its first to the next character's first (or the last dot).
  let a = cell * cellDots.across
  let b = min(dots.high, a + cellDots.across)
  if b <= a or dots[a].isNaN or dots[b].isNaN:
    return none(float)
  some(100.0 * (dots[b] - dots[a]) / (float(b - a) * dotM))

func dotAt(t: openArray[float], step: float, epoch: float): int =
  ## The dot across at the time `epoch`: the first step reached then (the last if it is later).
  let k = t.lowerBound(epoch)
  int(floor(float(min(k, t.high)) * step / dotM))

func cellsOf(t: openArray[float], step: float, m: Mark): Placed =
  ## The cells a mark takes, its number's after its line (one at least).
  let first = dotAt(t, step, m.startEpoch) div cellDots.across
  let ends = max(first + 1, dotAt(t, step, m.finishEpoch) div cellDots.across)
  let number = markNumber(m.side, m.number)
  Placed(first: first, last: ends - 1 + number.runeLen, number: number)

func overlaps(a, b: Placed): bool =
  a.row == b.row and a.first <= b.last and b.first <= a.last

func heightLabel(metres: float): Line =
  lineOf(altitude(metres))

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

func levelsOf(dots: openArray[float]): seq[Option[int]] =
  ## Each dot's height, in dots (none where there is no altitude).
  for e in dots:
    result.add(
      if e.isNaN:
        none(int)
      else:
        some(int(round(e / dotHeightM)))
    )

func lineTops(levels: openArray[Option[int]], bottom, columns: int): seq[int] =
  ## Of each character, the highest row of the profile in it, from the bottom (-1: none).
  result = newSeq[int](columns)
  for c in 0 ..< columns:
    result[c] = -1
    for x in c * cellDots.across ..< min(levels.len, (c + 1) * cellDots.across):
      if levels[x].isSome:
        result[c] = max(result[c], (levels[x].get - bottom) div cellDots.down)

func placedAbove(ps: seq[Placed], lineTop: seq[int]): seq[Placed] =
  ## The marks above, the shortest first, each on the lowest row over the profile where it meets no other.
  for q in ps.sortedByIt(it.last - it.first):
    var p = q
    p.row = 0
    for c in p.first .. min(p.last, lineTop.high):
      p.row = max(p.row, lineTop[c] + 1)
    while result.anyIt(it.overlaps(p)):
      inc p.row
    result.add p

func placedBelow(ps: seq[Placed]): seq[Placed] =
  ## The marks below, in the order they start, each on the first row where it fits with a cell to spare.
  var lanes: seq[int] ## of each row, the last cell taken
  for q in ps.sortedByIt((it.first, it.last)):
    var p = q
    p.row = lanes.len
    for k, last in lanes:
      if p.first > last + 1:
        p.row = k
        break
    if p.row == lanes.len:
      lanes.add -1
    lanes[p.row] = p.last
    result.add p

func markCells(ps: seq[Placed], row, columns: int): seq[Option[string]] =
  ## The characters of the marks on a row, by cell.
  result = newSeq[Option[string]](columns)
  for p in ps:
    if p.row == row:
      let ends = p.last - p.number.runeLen
      for c in p.first .. ends:
        result[c] = some(markLine)
      var c = ends + 1
      for r in p.number.runes:
        result[c] = some($r)
        inc c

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
    canvas: Braille, r: int, dots: seq[float], marked: seq[Option[string]], lead: Line
): Line =
  ## A row of the profile after `lead` (its height, or spaces): each character in the colour of its gradient, a mark
  ## where the profile leaves room.
  result = lead
  for c in 0 ..< canvas.columns:
    if not canvas.isEmpty(r, c):
      let g = gradientAt(dots, c)
      let styles =
        if g.isSome:
          shaded(gradientScale, (g.get + gradientLimit) / (2 * gradientLimit))
        else:
          @[]
      result.add Span(text: canvas.cell(r, c), styles: styles)
    elif c < marked.len and marked[c].isSome:
      result.add Span(text: marked[c].get, styles: @[styleName markStyle])
    else:
      result.add span(" ")
  result = result.stripped

func axisLine(length: float, gutter: int): Line =
  ## The distances under the profile, every `tickM`, the last with its unit.
  result = @[span(" ".repeat(gutter))]
  var at = 0 ## the next cell free
  let ticks = int(floor(length / tickM))
  for k in 0 .. ticks:
    let c = int(float(k) * tickM / dotM) div cellDots.across
    let figure = count(int64(round(float(k) * tickM / 1000)))
    let label = (if k == ticks: lineOf(Amount(figure & "km"))
    else: @[span(figure)])
    if c < at:
      continue
    result.add span(" ".repeat(c - at))
    result.add label
    at = c + label.text.runeLen
  result = result.stripped

func sketch*(elev, t: openArray[float], step: float, marks: seq[Mark]): Sketch =
  ## The profile of altitudes `elev` (metres, NaN where there is none) at even steps of `step` metres, reached at the
  ## times `t`, with its marks.  Empty with no altitude.
  doAssert elev.len == t.len
  let dots = dotsOf(elev, step)
  let levels = levelsOf(dots)
  let known = levels.filterIt(it.isSome).mapIt(it.get)
  if known.len == 0:
    return
  let heights = elev.filterIt(not it.isNaN)
  result.lowest = heights.min
  result.highest = heights.max
  result.sparkline = sparkline(elev)
  let bottom = floorDiv(known.min, cellDots.down) * cellDots.down
    ## the lowest dot of the bottom row
  let profileRows = (known.max - bottom) div cellDots.down + 1
  var columns = (dots.len + cellDots.across - 1) div cellDots.across
  var ups, downs: seq[Placed]
  for m in marks:
    let p = cellsOf(t, step, m)
    columns = max(columns, p.last + 1)
    case m.side
    of msAbove:
      ups.add p
    of msBelow:
      downs.add p
  let above = placedAbove(ups, lineTops(levels, bottom, columns))
  let below = placedBelow(downs)
  var rows = profileRows
  for p in above:
    rows = max(rows, p.row + 1)
  let top = bottom + rows * cellDots.down - 1 ## the highest dot of the top row
  let canvas = drawn(levels, columns * cellDots.across, rows, top)
  let highest = heightLabel(float(top) * dotHeightM)
  let lowest = heightLabel(float(bottom) * dotHeightM)
  let gutter = max(highest.text.runeLen, lowest.text.runeLen) + 1
    ## the heights, right-aligned, and a space
  for r in 0 ..< rows:
    let label = (if r == 0: highest elif r == rows - 1: lowest else: @[])
    let lead =
      @[span(" ".repeat(gutter - 1 - label.text.runeLen))] & label & @[span(" ")]
    result.lines.add profileRow(
      canvas, r, dots, markCells(above, rows - 1 - r, columns), lead
    )
  result.lines.add axisLine(step * float(elev.len - 1), gutter)
  var lanes = 0
  for p in below:
    lanes = max(lanes, p.row + 1)
  for lane in 0 ..< lanes:
    var l = @[span(" ".repeat(gutter))]
    for m in markCells(below, lane, columns):
      l.add(
        if m.isSome:
          Span(text: m.get, styles: @[styleName markStyle])
        else:
          span(" ")
      )
    result.lines.add l.stripped
