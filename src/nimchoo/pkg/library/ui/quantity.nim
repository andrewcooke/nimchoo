## What kind of figure a value is (`subject/values`): a distance, a time, a height, a gradient, a speed, a heart rate, a
## temperature or a count.  The kind says
## everything about how the figure is written and read, once for every value of it: the figure with its unit (in a
## table's cell, as a total), an end of a range typed on the command line (`ranges.nim`), and the unit a bare number is
## given (after asking).  Pure.

import std/[math, options, strutils]
import ../../../core/line
import ./[interval, ranges, units]

{.push raises: [].}

type Quantity* = enum
  ## What kind of figure: each kept in its own unit (`ranges.NumRange`), written as the rules of `ui` say.
  quDistance ## metres, written in km
  quDuration ## seconds, written as an interval (`4h41m`)
  quExactDuration
    ## seconds, written to the second at every size (`1h50m50s`): a time compared with others (a climb's), where two
    ## that differ by seconds must not look the same (`interval.exactInterval`)
  quHeight ## metres climbed, written with a "+" (`units.climbed`)
  quGradient ## per cent
  quSpeed ## kmh
  quHeartRate ## beats a minute
  quTemperature ## degrees Celsius, whole (`18°C`)
  quCount ## a number of things (or of what has no unit: an impulse)

func written*(q: Quantity, x: float): Amount =
  ## The figure with its unit, as it is written everywhere: in a table's cell (the heading is the value's name) and as a
  ## total on the last line of a listing (`108.2km`, `+718m`, `7.4%`, `4h41m`, `1,122`).
  case q
  of quDistance:
    km(x)
  of quDuration:
    interval(x)
  of quExactDuration:
    exactInterval(x)
  of quHeight:
    climbed(x)
  of quGradient:
    Amount(formatFloat(x, ffDecimal, 1) & "%")
  of quSpeed:
    Amount(formatFloat(x, ffDecimal, 1) & "kmh")
  of quHeartRate:
    Amount(count(int64(round(x))) & "bpm")
  of quTemperature:
    Amount($int64(round(x)) & "°C")
  of quCount:
    Amount(count(int64(round(x))))

func speedOver*(distanceM, seconds: float): Amount =
  ## "21.8kmh": the average over the distance; not recorded if it took no time.
  if seconds > 0:
    written(quSpeed, distanceM / seconds * 3.6)
  else:
    noAmount

func timeOver*(distanceM, seconds: float): Line =
  ## "29m53s@25.0kmh": the time that the distance took, to the second, and the average speed.
  figureAt(lineOf(exactInterval(seconds)), lineOf(speedOver(distanceM, seconds)))

func unitAfter(q: Quantity): Option[string] =
  ## The unit that follows the number as `written` writes it; none where the unit is part of the number (an interval).
  case q
  of quDistance:
    some("km")
  of quHeight:
    some("m")
  of quGradient:
    some("%")
  of quSpeed:
    some("kmh")
  of quHeartRate:
    some("bpm")
  of quTemperature:
    some("°C")
  of quCount:
    some("")
  of quDuration, quExactDuration:
    none(string)

func writtenRange*(q: Quantity, lo, hi: Option[float]): Amount =
  ## A range, its ends written as `written` writes a figure: `..115bpm`, `164bpm..`, `115..130bpm`: the unit once, after
  ## the last number (at each end where it is part of the number: `1h00m..2h30m`).
  doAssert lo.isSome or hi.isSome, "a range has an end"
  if lo.isNone:
    return Amount(".." & $written(q, hi.get))
  if hi.isNone:
    return Amount($written(q, lo.get) & "..")
  let first = $written(q, lo.get)
  let unit = unitAfter(q)
  Amount(
    (if unit.isSome: first[0 ..< first.len - unit.get.len] else: first) & ".." &
      $written(q, hi.get)
  )

func endParser*(q: Quantity): EndParser =
  ## How an end of a range of the figure is read: with its unit (`40km`, `2h30m`, `500m`), which may be left out where
  ## it can have no other (`140bpm`, `140`).
  case q
  of quDistance:
    metresEnd
  of quHeight:
    heightEnd
  of quDuration, quExactDuration:
    secondsEnd
  of quGradient:
    numberOf["%"]
  of quSpeed:
    numberOf["kmh"]
  of quHeartRate:
    numberOf["bpm"]
  of quTemperature:
    numberOf["°C"]
  of quCount:
    numberEnd

func distanceFill(v, unit: string): Option[string] =
  fillUnits(v, unit, distanceUnitsBelow)

func timeFill(v, unit: string): Option[string] =
  fillUnits(v, unit, timeUnitsBelow)

type Fill* = object ## How a bare number of a range is given its unit (after asking).
  unit*: string ## the unit given when nothing says otherwise (`km`)
  add*: proc(v, unit: string): Option[string] {.nimcall, noSideEffect, raises: [].}
    ## the range with its units filled in (`ranges.fillUnits`)

func fill*(q: Quantity): Option[Fill] =
  ## The unit a bare number is given in a range of the figure; none: there is nothing to
  ## ask, as it has no unit, or can have no other.
  case q
  of quDistance:
    some(Fill(unit: "km", add: distanceFill))
  of quHeight:
    some(Fill(unit: "m", add: distanceFill))
  of quDuration:
    some(Fill(unit: "h", add: timeFill))
  of quExactDuration:
    some(Fill(unit: "m", add: timeFill)) # (a time to the second is short: a climb's)
  of quGradient, quSpeed, quHeartRate, quTemperature, quCount:
    none(Fill)

func forms*(q: Quantity): string =
  ## Examples of a range, as the help and the problems say them.
  case q
  of quDistance:
    "40km.. (40 or more), 10km..50km, ..5km (up to 5), 500m.., 42km~2km (40 to 44)"
  of quDuration:
    "1h.. (an hour or more), 30m..2h, ..45m (up to 45 minutes), 2h~15m"
  of quExactDuration:
    "20m.. (20 minutes or more), 15m..25m, ..1h30m (up to an hour and a half), 1h40m~2m"
  of quHeight:
    "1000m.. (1000 or more), 200m..500m, ..100m (up to 100), 1km~100m"
  of quGradient:
    "5%.. (5% or more), 3..8%, ..2% (up to 2%), 6%~1 (5 to 7%)"
  of quSpeed:
    "25kmh.. (25 or more), 20..30kmh, ..15kmh (up to 15), 25~2kmh"
  of quHeartRate:
    "140bpm.. (140 or more), 120..150bpm, ..130bpm (up to 130), 140~5bpm"
  of quTemperature:
    "20°C.. (20 or more), 5..15°C, ..0°C (up to 0), 18~3°C"
  of quCount:
    "3.. (3 or more), 2..5, ..1 (up to 1), 10~2"

func units*(q: Quantity): string =
  ## What the units of a range are, said after its forms ("" for none).
  case q
  of quDistance, quHeight: "units km and m"
  of quDuration, quExactDuration: "units d h m s, as printed"
  of quGradient: "in %, which may be left out"
  of quSpeed: "in kmh, which may be left out"
  of quHeartRate: "in bpm, which may be left out"
  of quTemperature: "in °C, which may be left out"
  of quCount: "a number, no unit"
