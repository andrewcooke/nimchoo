## The profile of a ride, or of a part of one, drawn in braille (`ui/braille`): its altitude as a line, to a `Scale`.  A
## ride's is fixed, so that a longer ride is wider and a hillier one higher (where the stretch chosen would be wider than
## the window it is smaller both ways, the shape the same, on the same axis); a sector's fills the width there is, its
## heights in proportion, so that a slope looks as steep on any (`filling`).  Either, if it would be too high for the
## window, has more metres up a dot, as few as fit.  Each character's dots in the colour of the gradient there, from the theme's scale `gradient`
## (−`gradientLimit` at 0, +`gradientLimit` at 1), whatever the scale; the heights of its top and its bottom at the left;
## under it its axis, dots of braille in `hide`, plain (brighter) over the stretch chosen (a climb, a best time:
## `about.About`), or in the colour of a band where the ride was mostly in it (a heart-rate zone), then the distance every `Scale.tick`.  Over a ride's is its
## overview, a sparkline: the profile in one row, its length to a fixed scale of its own (`sparkAlong`), the part out of
## sight in `hide`, in a window between arrows (`arrowed`).  Several profiles to be compared are drawn in one `Frame`, so that each is where the others are.  Pure.

import std/[algorithm, math, options, sequtils, strutils, tables, unicode]
import ../../../core/line
import ../../library/ui/[braille, laidout, quantity, units]

{.push raises: [].}

const
  gradientLimit = 12.0
    ## the gradient (per cent) at either end of the scale: steeper is drawn as this, up or down
  gradientScale* = "gradient" ## the theme's scale the dots are coloured from
  sparkAlong = 1250.0
    ## metres along the ground for each dot across of a sparkline (2.5km a character), more if it would not fit
  sparkRows = 1 ## the rows over the profile: its sparkline
  axisRows* = 2 ## the rows under the profile: its axis and the distances
  edges = 2 ## the columns that the window's marks may cover, one at each edge
  axis = "⠤"
    ## the axis: dots in the columns of the profile's, in `axisStyle` but where it is marked
  axisStyle = "hide"
  unseenStyle = "hide" ## the part of the sparkline that is not in sight

type
  Scale* = object ## how large a profile is drawn
    along*: float ## metres along the ground for each dot across
    up*: float ## metres up for each dot
    tick*: float ## metres between the distances under it

  Frame* = object
    ## what a profile is drawn in, of several drawn alike: the heights and the length of all of them
    heights*: Slice[float]
    length*: float ## metres

const
  rideScale* = Scale(along: 250.0, up: 20.0, tick: 5000.0)
    ## a ride's: 500m a character, 5km (between the distances) in ten; smaller if the stretch chosen would not fit
    ## (`zoomedOut`), and lower if the ride would not (`fitted`)
  steepened = 5.0
    ## how much higher a sector is drawn than it is long: a steady 7% over a window of 100 columns is some 16 rows
  tickCells = 10 ## the characters between a sector's distances, or more
  leastCells = 10
    ## a sector is no narrower than this, however narrow the window (it can be scrolled)

func zoomedOut(s: Scale, times: int): Scale =
  ## The scale smaller `times` over, by √2 each, both ways; the distances twice as far apart each time it is half (so ten
  ## characters or seven, a ride's).
  let by = pow(2.0, float(times) / 2)
  Scale(
    along: s.along * by, up: round(s.up * by), tick: s.tick * float(1 shl (times div 2))
  )

func spread*(values: openArray[float], step, along: float): seq[float] =
  ## Values (one at least) at even steps of `step` metres as they are at each dot across, `along` metres apart from the
  ## start: on a straight line between the steps either side, NaN where either has none.
  let n = int(floor(step * float(values.high) / along)) + 1
  for x in 0 ..< n:
    let at = float(x) * along / step
    let i = min(values.high, int(floor(at)))
    let part = at - float(i)
    result.add(
      if part == 0 or i == values.high:
        values[i]
      elif values[i].isNaN or values[i + 1].isNaN:
        NaN
      else:
        values[i] + part * (values[i + 1] - values[i])
    )

func gradientAt(dots: openArray[float], along: float, cell: int): Option[float] =
  ## The gradient (per cent) along a character's dots: from its first to the next character's first (or the last dot).
  let a = cell * cellDots.across
  let b = min(dots.high, a + cellDots.across)
  if b <= a or dots[a].isNaN or dots[b].isNaN:
    return none(float)
  some(100.0 * (dots[b] - dots[a]) / (float(b - a) * along))

func gradientStyles(gradient: float): seq[StyleName] =
  ## The colour of a gradient (per cent).
  shaded(gradientScale, (gradient + gradientLimit) / (2 * gradientLimit))

func gradientsOver*(elev: openArray[float], step, length: float): Option[Slice[float]] =
  ## The least and the greatest gradient (per cent) of the profile's stretches of `length` metres, one after another from
  ## its start (a shorter one at its end is left out); none if none has its heights.
  let along = length / float(cellDots.across)
  let dots = elev.spread(step, along)
  let known = toSeq(0 ..< dots.high div cellDots.across)
    .mapIt(dots.gradientAt(along, it))
    .filterIt(it.isSome)
    .mapIt(it.get)
  if known.len > 0:
    result = some(known.min .. known.max)

func profileFigures*(
    heights: Slice[float], length: float, gradients: Option[Slice[float]]
): seq[Line] =
  ## The values of a profile's headline: "401..694m@101.5km", and "-5.9%..5.6%", each gradient in its colour on the
  ## drawing (in `key`).
  result =
    @[lineOf(altitudes(heights.a, heights.b)) & @[span("@")] & lineOf(km(length))]
  if gradients.isSome:
    func coloured(g: float): Line =
      lineOf(written(quGradient, g)).mapIt(
        Span(text: it.text, styles: gradientStyles(g) & styleName"key" & it.styles)
      )

    result.add coloured(gradients.get.a) & @[span("..")] & coloured(gradients.get.b)

type Mark = tuple[cells: Slice[int], styles: seq[StyleName]]
  ## characters of the axis that stand out, and how

func dotAt(t: openArray[float], step, along, epoch: float): int =
  ## The dot across at the time `epoch`: the first step reached then (the last if it is later).
  let k = t.lowerBound(epoch)
  int(floor(float(min(k, t.high)) * step / along))

func bandMarks(t: openArray[float], step, along: float, a: About): seq[Mark] =
  ## Where the profile is mostly in the band, in its colour (`about.mostIn`).
  let pieces = toSeq(0 ..< t.high).mapIt(
      (
        cell: int(float(it) * step / along) div cellDots.across,
        extent: Extent(start: t[it], finish: t[it + 1]),
      )
    )
  let most = a.bands.mostIn(pieces)
  for c in toSeq(most.keys).sorted:
    if most.getOrDefault(c) == a.band:
      if result.len > 0 and result[^1].cells.b == c - 1:
        result[^1].cells.b = c
      else:
        result.add (c .. c, a.styles)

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

func levelOf(metres, dotHeight: float): int =
  ## A height, in dots.
  int(round(metres / dotHeight))

func bottomOf(level: int): int =
  ## The lowest dot of the row that the height (in dots) is in.
  floorDiv(level, cellDots.down) * cellDots.down

func rowsOf*(heights: Slice[float], dotHeight: float): int =
  ## The rows of the profile between the heights, a dot `dotHeight` metres.
  (levelOf(heights.b, dotHeight) - bottomOf(levelOf(heights.a, dotHeight))) div
    cellDots.down + 1

func fitted*(s: Scale, heights: Slice[float], rows: int): Scale =
  ## The scale with as few more metres up a dot as draw the heights in `rows` rows (one at least), to a metre, or to a
  ## twentieth of a dot if that is less.
  result = s
  let finer = min(1.0, s.up / 20)
  while rowsOf(heights, result.up) > max(1, rows):
    result.up += finer

func sparkAlongFor(length: float, columns: int): float =
  ## The metres for each dot across of the sparkline of a ride so long: `sparkAlong`, or more, to fit in the columns.
  let dots = max(1, columns) * cellDots.across
  max(sparkAlong, length / float(dots - 1) * (1 + 1e-9))

func sparkline*(elev: openArray[float], step: float, along = sparkAlong): Line =
  ## The profile in one row, lowest to highest, a dot `along` metres.
  let heights = elev.heights
  if heights.isNone:
    return @[]
  let (lo, hi) = (heights.get.a, heights.get.b)
  let levels = elev.spread(step, along).mapIt(
      if it.isNaN:
        none(int)
      elif hi > lo:
        some(int(round((it - lo) / (hi - lo) * float(cellDots.down - 1))))
      else:
        some(0)
    )
  let columns = (levels.len + cellDots.across - 1) div cellDots.across
  let row = lineThrough(levels, columns * cellDots.across, 1, cellDots.down - 1)
  @[span(row.text[0])]

func sparkSeen(spark: Line, seen: Slice[int], columns: int, scale: float): Line =
  ## The sparkline of a profile `columns` wide, each of which is `scale` of its characters, the part outside the columns
  ## `seen` of the profile in `unseenStyle`; some of it is always seen.
  let text = spark.text
  let n = text.runeLen
  let first = int(round(float(max(0, seen.a)) * scale)).clamp(0, n - 1)
  let last =
    if seen.b + 1 >= columns:
      n
    else:
      int(round(float(seen.b + 1) * scale)).clamp(first + 1, n)
  func unseen(a, b: int): Span =
    Span(text: text.runeSubStr(a, b - a), styles: @[styleName unseenStyle])

  @[unseen(0, first), span(text.runeSubStr(first, last - first)), unseen(last, n)]

const (before, after) = ("< ", " >") ## the arrows either side of a sparkline in a window
const arrowsWidth = before.len + after.len

func arrowed(spark: Line, seen: Slice[int], columns: int): Line =
  ## The sparkline of a profile `columns` wide between arrows, saying that it moves the profile: one in `unseenStyle` when
  ## none of the profile is out of sight that way, the columns `seen` being in the window.
  func arrow(text: string, more: bool): Span =
    Span(text: text, styles: (if more: @[] else: @[styleName unseenStyle]))

  @[arrow(before, seen.a > 0)] & spark & @[arrow(after, seen.b + 1 < columns)]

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
          gradientStyles(g.get)
        else:
          @[]
      result.add Span(text: canvas.cell(r, c), styles: styles)
    else:
      result.add span(" ")
  result = result.stripped

func margin*(gutter: int, label: Line = @[]): Line =
  ## What is left of a drawing: `gutter` columns, with a label at their right, if it has one, and a space after it.
  if label.len == 0:
    @[span(" ".repeat(gutter))]
  else:
    @[span(" ".repeat(gutter - 1 - label.text.runeLen))] & label & @[span(" ")]

func distances(length: float, scale: Scale, gutter, columns: int): Line =
  ## The distances under the profile, every `tick`, the last with its unit: those that end within `columns`.
  result = margin(gutter)
  var at = 0 ## the next cell free
  func cellOf(k: int): int =
    int(float(k) * scale.tick / scale.along) div cellDots.across

  func figureOf(k: int): string =
    plainNumber(round(float(k) * scale.tick / 100) / 10)

  var ticks = int(floor(length / scale.tick))
  while ticks > 0 and ticks.cellOf + ticks.figureOf.len + len("km") > columns:
    dec ticks
  for k in 0 .. ticks:
    let c = k.cellOf
    let label =
      (if k == ticks: lineOf(Amount(k.figureOf & "km"))
      else: @[span(k.figureOf)])
    if c < at:
      continue
    result.add span(" ".repeat(c - at))
    result.add label
    at = c + label.text.runeLen
  result = result.stripped

func axisLine(columns, gutter: int, marks: seq[Mark]): Line =
  ## The axis under the profile, with its marks.
  result = margin(gutter)
  var next = 0
  func axisTo(last: int, styles: seq[StyleName]): Span =
    result = Span(text: axis.repeat(max(0, last - next + 1)), styles: styles)

  for (cells, styles) in marks:
    let last = min(cells.b, columns - 1)
    result.add axisTo(cells.a - 1, @[styleName axisStyle])
    next = cells.a
    result.add axisTo(last, styles)
    next = last + 1
  result.add axisTo(columns - 1, @[styleName axisStyle])

func topOf(heights: Slice[float], up: float): int =
  ## The highest dot of the top row.
  bottomOf(levelOf(heights.a, up)) + rowsOf(heights, up) * cellDots.down - 1

func gutter*(frame: Frame, scale: Scale): int =
  ## The columns before a profile: its heights, right-aligned, and a space.
  let highest = heightLabel(float(topOf(frame.heights, scale.up)) * scale.up)
  let lowest =
    heightLabel(float(bottomOf(levelOf(frame.heights.a, scale.up))) * scale.up)
  max(highest.text.runeLen, lowest.text.runeLen) + 1

func columns*(frame: Frame, scale: Scale): int =
  ## The characters across that a profile as long as the frame takes.
  (int(floor(frame.length / scale.along)) + cellDots.across) div cellDots.across

func tickFor(cell: float): float =
  ## The metres between distances where a character is `cell` metres: 1, 2 or 5 of the hundreds, thousands..., the least
  ## that leaves `tickCells` characters.
  result = 100.0
  while true:
    for k in [1.0, 2.0, 5.0]:
      if result * k >= cell * float(tickCells):
        return result * k
    result *= 10

func filling*(frame: Frame, columns, rows: int): Scale =
  ## The scale at which what is in the frame fills the columns, its heights beside it, and is `steepened`; lower if it
  ## would not fit in `rows` rows.
  var gutter = 0
  while true:
    let across = max(leastCells, columns - gutter) * cellDots.across
    let along = frame.length / float(across - 1) * (1 - 1e-9)
      # (a hair less, so that the last dot is within the length)
    let tick = tickFor(along * float(cellDots.across))
    result =
      Scale(along: along, up: along / steepened, tick: tick).fitted(frame.heights, rows)
    if frame.gutter(result) <= gutter:
      return
    gutter = frame.gutter(result)

func drawnIn*(
    elev: openArray[float],
    step: float,
    frame: Frame,
    scale: Scale,
    rows: int,
    marks: seq[Mark] = @[],
    within = unbounded,
): Pictured =
  ## The profile (`sketch`) in a frame, which it is in, at a scale that fits in `rows` rows, standing on its axis (blank
  ## rows above it if it is lower), the axis with its `marks`, the distances `within` so
  ## many.
  let dots = elev.spread(step, scale.along)
  let levels = dots.mapIt(
    if it.isNaN:
      none(int)
    else:
      some(levelOf(it, scale.up))
  )
  let profileRows = rowsOf(frame.heights, scale.up)
  let columns = frame.columns(scale)
  let top = topOf(frame.heights, scale.up)
  let canvas = lineThrough(levels, columns * cellDots.across, profileRows, top)
  let gutter = frame.gutter(scale)
  for _ in profileRows ..< rows:
    result.lines.add @[]
  for r in 0 ..< profileRows:
    let label =
      if r == 0 or r == profileRows - 1:
        let dot = (if r == 0: top else: top - profileRows * cellDots.down + 1)
        heightLabel(float(dot) * scale.up)
      else:
        @[]
    let lead = margin(gutter, label)
    result.lines.add profileRow(canvas, r, dots, scale.along, lead)
  result.lines.add axisLine(columns, gutter, marks)
  result.lines.add distances(frame.length, scale, gutter, within)

func sketch*(
    elev, t: seq[float], step: float, columns = unbounded, rows = unbounded
): Picture =
  ## The profile of altitudes `elev` (metres, NaN where there is none, but one at least) at even steps of `step` metres,
  ## reached at the times `t`, in `rows` lines at most (four at least: its sparkline, the
  ## profile, its axis and the distances), to `rideScale`, but the stretch chosen in `columns`; what is chosen is by the time.
  doAssert elev.len == t.len
  let frame = Frame(heights: elev.heights.get, length: step * float(elev.len - 1))
  let usual = rideScale.fitted(frame.heights, rows - axisRows - sparkRows)
  let profileRows = rowsOf(frame.heights, usual.up)
  let sparkScale = sparkAlongFor(frame.length, columns - edges - arrowsWidth)
  let inWindow = columns < unbounded
  let spark = sparkline(elev, step, sparkScale)
  result = proc(chosen: Option[About]): Pictured =
    var times = 0
    while true:
      let scale = usual.zoomedOut(times).fitted(frame.heights, profileRows)
        # (a low profile can lie across one row more when it is smaller)
      let (gutter, across) = (frame.gutter(scale), frame.columns(scale))
      var marks: seq[Mark]
      var inSight = none(Slice[int]) # (a stretch, which is to be whole in the window)
      if chosen.isSome:
        case chosen.get.kind
        of abStretch:
          let cells = cellsOf(t, step, scale.along, chosen.get.extent)
          marks = @[(cells, newSeq[StyleName]())]
          inSight = some(cells)
        of abBand:
          marks = bandMarks(t, step, scale.along, chosen.get)
      if inSight.isNone or inSight.get.len <= max(1, columns - edges):
        result = drawnIn(elev, step, frame, scale, profileRows, marks)
        result.marked = marks.len > 0
        result.inSight = inSight.map(
          func (c: Slice[int]): Slice[int] =
            c.a + gutter .. c.b + gutter
        )
        result.lines.insert(
          if inWindow:
            spark.arrowed(0 ..< across, across)
          else:
            spark,
          0,
        )
        result.overview = some(
          Overview(
            proc(seen: Slice[int]): Line =
              let within = seen.a - gutter .. seen.b - gutter
              let line = sparkSeen(spark, within, across, scale.along / sparkScale)
              if inWindow:
                line.arrowed(within, across)
              else:
                line
          )
        )
        return
      inc times
