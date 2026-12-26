## An effort beside another on the same sector: how far ahead of it, or behind, in seconds, at each place along the way
## (`gapTo`), drawn as a line in two rows of braille (`gapLines`).  Two efforts drawn as time against distance are one
## line, as they differ by a few parts in a hundred; the difference alone fills the rows: a slope is time won or lost
## little by little, a cliff a stop.
##
## The efforts drawn are to be compared as the cursor goes from one to the next, so a dot is as many seconds and a
## colour as great a gap for them all (`gapScale`); what moves is the line of no gap (marked, in `hide`), to where the
## effort's own line fits.  Eight dots are few: the scale fits `fitted` of the efforts, and the slowest go along the
## edge.
##
## The two are matched by where they were, not by the distance each had ridden: those differ by up to 5%, which over a
## long climb is minutes.  Pure.

import std/[algorithm, math, options, sequtils]
import ../../../core/line
import ../../library/geo/geo
import ../../library/ui/braille
from ../altitude/drawing import margin

{.push raises: [].}

const
  gapRows* = 2 ## the rows of a gap's drawing
  gapStyle* = "effort"
    ## the theme's scale it is coloured from: behind at 0, level at 0.5, ahead at 1
  zeroStyle = "hide" ## the line of no gap
  fitted = 0.8 ## the part of the efforts that the scale fits
  dots = gapRows * cellDots.down
  bandPart = 0.06
  bandSteps = 20
    ## how far from its share of the way a place is looked for: this part of the length, and as many steps
  unreached = 1e300
    ## more than any sum of squares (not `Inf`, which a checked build refuses to add to)

type
  Trace* = object
    ## an effort's trace: at each step along the ground, where it was and when
    lon*, lat*: seq[float]
    t*: seq[float] ## seconds from its start

  GapScale* = object ## how the gaps of the efforts drawn together are drawn
    dot*: float ## seconds up for each dot
    full*: float ## the gap, ahead or behind, at either end of the colours

func matched(a, b: Trace, places: seq[int]): seq[int] =
  ## For each of the steps `places` of `a` (in order), the step of `b` that was there: those that together are nearest
  ## and never go back, from its first to its last (dynamic programming: of all the ways to match them, the least sum of
  ## the squares of the distances).
  if places.len == 1: # (too short to say more than when it began)
    return @[0]
  let proj = projection(a.lon[0], a.lat[0])
  let there = toSeq(0 .. b.lon.high).mapIt(proj.project(b.lon[it], b.lat[it]))
  let band = int(bandPart * float(b.t.len)) + bandSteps
  func within(j: int): Slice[int] =
    ## The steps of `b` looked at for the place `j`.
    let middle = places[j] * b.t.high div a.t.high
    max(0, middle - band) .. min(b.t.high, middle + band)

  var sums: seq[float]
    # (the least sum up to the last place, by the step of `b` it is at)
  var froms: seq[seq[int32]]
    # (of each place, by its step of `b`, the step of the place before)
  for j, place in places:
    let here = proj.project(a.lon[place], a.lat[place])
    let steps = within(j)
    var now = newSeq[float](steps.len)
    var came = newSeq[int32](steps.len)
    var least = unreached
    var at = steps.a
    let before = (if j > 0: within(j - 1) else: 0 .. -1)
    var k = before.a
    for i in steps:
      if j > 0:
        while k <= min(i, before.b):
          if sums[k - before.a] < least:
            least = sums[k - before.a]
            at = k
          inc k
      elif i == 0:
        least = 0.0
      else:
        least = unreached # (it starts at its start)
      now[i - steps.a] = least + (there[i].x - here.x) ^ 2 + (there[i].y - here.y) ^ 2
      came[i - steps.a] = int32(at)
    sums = now
    froms.add came
  result = newSeq[int](places.len)
  var i = b.t.high
  for j in countdown(places.high, 0):
    result[j] = i
    i = int(froms[j][i - within(j).a])

func gapTo*(a, b: Trace, every: int): seq[float] =
  ## How far `a` is ahead of `b`, in seconds (behind: below 0), at each place it was, `every` so many of its steps.
  let places = toSeq(countup(0, a.t.high, every))
  let ends =
    if places[^1] < a.t.high:
      @[a.t.high]
    else:
      @[]
  let at = matched(a, b, places & ends)
    # (their ends together, not the last place and an end)
  for j, place in places:
    result.add b.t[at[j]] - a.t[place]

func rangeOf(gap: seq[float]): Slice[float] =
  ## From the furthest behind to the furthest ahead, no gap among them.
  min(0.0, gap.min) .. max(0.0, gap.max)

func gapScale*(gaps: seq[seq[float]]): GapScale =
  ## The scale at which `fitted` of the gaps (one at least) fit, or more; a dot is a second at least.
  func mostOf(xs: seq[float]): float =
    xs.sorted[int(ceil(fitted * float(xs.len))) - 1]

  let ranges = gaps.mapIt(it.rangeOf)
  let dot = max(1.0, mostOf(ranges.mapIt(it.b - it.a)) / float(dots - 1))
  GapScale(dot: dot, full: max(dot, mostOf(ranges.mapIt(max(it.b, -it.a)))))

func zeroAt(range: Slice[float], scale: GapScale): int =
  ## The dot of no gap, up from the bottom: where all of the gap fits, what is left shared above and below; if it does
  ## not, its greater side is cut, and as much as half the rows kept for the other.
  let ahead = int(round(range.b / scale.dot))
  let behind = int(round(-range.a / scale.dot))
  let spare = dots - 1 - ahead - behind
  if spare >= 0:
    behind + spare div 2
  elif behind >= ahead:
    dots - 1 - min(ahead, dots div 2 - 1)
  else:
    min(behind, dots div 2 - 1)

func gapLines*(gap: seq[float], scale: GapScale, columns, gutter: int): seq[Line] =
  ## The gap (a value for each dot across; none at all, the line of no gap alone) in `gapRows` lines, after `gutter`
  ## columns, `0` before the line of no gap.
  let zero = (if gap.len > 0: zeroAt(gap.rangeOf, scale) else: dots div 2)
  let levels = gap.mapIt(some(clamp(zero + int(round(it / scale.dot)), 0, dots - 1)))
  let width = columns * cellDots.across
  let drawn = lineThrough(levels, width, gapRows, dots - 1)
  var none = braille(width, dots)
  for c in 0 ..< columns:
    none.dot(c * cellDots.across, dots - 1 - zero)
  for r in 0 ..< gapRows:
    let here = (dots - 1 - zero) div cellDots.down == r
    var line = margin(
      gutter,
      if here:
        plain("0")
      else:
        @[],
    )
    for c in 0 ..< columns:
      if not drawn.isEmpty(r, c):
        let first = c * cellDots.across
        let of2 = gap[first .. min(gap.high, first + cellDots.across - 1)]
        line.add Span(
          text: drawn.cell(r, c),
          styles: shaded(gapStyle, 0.5 + of2.sum / float(of2.len) / (2 * scale.full)),
        )
      elif here:
        line.add span(none.cell(r, c), zeroStyle)
      else:
        line.add span(" ")
    result.add line
