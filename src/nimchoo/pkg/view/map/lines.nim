## The values of the things on a map along their distance: what its plots draw, a line a thing (a ride).  Contributed
## by the packages that know them (`map/lines`), as readings at instants (the heart rate, the altitude ...); one of
## those of a subject is its distance (`along`), by which the others are put at places.  They are given to the page at
## even steps of distance (`sampled`), each the mean of the readings nearest it, so that a line is as long as its ride
## and not as its time, and the lines of many rides are not more than a page can draw (`stepsFor`).  Pure, but for the
## point.

import std/[math, strutils]
import ../../../core/[errors, extension, line]
import ../../spine/user/session

{.push raises: [].}

type
  LinePoint* = tuple[t: int64, value: float]
    ## an instant (Unix seconds) and a value; NaN: none (a break)

  MakeLine* =
    proc(st: Session, thing: int64): seq[LinePoint] {.nimcall, raises: [StoreError].}
    ## The values of one thing, in time order, from the data as they are now; none if it has none.

  MapLine* = object
    subject*: string ## the subject whose things have it ("activities")
    name*: string
      ## what it is chosen by on the page ("heartrate"); unlike any of the subject's frames, as both are fetched by name
    summary*: Line ## one line, markup (`~"..."`)
    unit*: string ## of its values; "s" is written as a time
    shown*: bool ## one of those plotted until others are chosen
    along*: bool
      ## the distance, in km: what the others are plotted along, itself not plotted
    tables*: seq[string]
      ## the tables it reads, whose work (`upkeep/tasks`) is brought up to date first
    make*: MakeLine

const mapLinePoint* = extensionPoint(MapLine, "map/lines")
  ## The values the packages that know a subject offer the plots of its map.

const
  finestKm* = 0.01 ## the finest step, about what is ridden between two readings
  mostValues* = 400_000
    ## of all the lines together, about 2MB: with more the step is wider
  widestGapKm = 0.1 ## a gap no wider than this is drawn across

func sampled*(along, values: openArray[LinePoint]): seq[float] =
  ## The values at every `finestKm` of the distance `along` (from 0 to its end): each the mean of those nearest it, or
  ## between its neighbours if they are near (`widestGapKm`), else NaN.  A value before the first distance or after the
  ## last is left out.
  if along.len == 0:
    return
  let steps = max(0, int(round(along[^1].value / finestKm)))
  var sums = newSeq[float](steps + 1)
  var counts = newSeq[int](steps + 1)
  var k = 0
  for (t, v) in values:
    if v.isNaN or t < along[0].t or t > along[^1].t:
      continue
    while k + 1 < along.len and along[k + 1].t <= t:
      inc k
    var d = along[k].value
    if k + 1 < along.len and along[k + 1].t > along[k].t:
      d +=
        (along[k + 1].value - d) * float(t - along[k].t) /
        float(along[k + 1].t - along[k].t)
    if d.isNaN:
      continue
    let at = clamp(int(round(d / finestKm)), 0, steps)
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
