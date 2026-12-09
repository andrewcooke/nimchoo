## What kind of figure a value is (`subject/values`): a distance, a time, a height, a gradient, a speed, a heart rate or a
## count.  The kind says
## everything about how the figure is written and read, once for every value of it: the unit in a table's heading, a cell,
## a total, an end of a range typed on the command line (`ranges.nim`), and the unit a bare number is given (after
## asking).  Pure.

import std/[math, options, strutils]
import ./[interval, ranges, units]

{.push raises: [].}

type Quantity* = enum
  ## What kind of figure: each kept in its own unit (`ranges.NumRange`), written as the rules of `ui` say.
  quDistance ## metres, written in km
  quDuration ## seconds, written as an interval (`4h41m`)
  quExactDuration
    ## seconds, written to the second at every size (`1h50m50s`): a time compared with others (a climb's), where two
    ## that differ by seconds must not look the same (`interval.exactInterval`)
  quHeight ## metres, written in m
  quGradient ## per cent
  quSpeed ## kmh
  quHeartRate ## beats a minute
  quCount ## a number of things (or of what has no unit: an impulse)

func heading*(q: Quantity, name: string): string =
  ## The heading of a table's column of the figure: the unit after a slash when every cell is a bare number
  ## (`distance/km`); a time keeps its units in its cells (`4h41m`), which vary from row to row.
  case q
  of quDistance:
    name & "/km"
  of quHeight:
    name & "/m"
  of quGradient:
    name & "/%"
  of quSpeed:
    name & "/kmh"
  of quHeartRate:
    name & "/bpm"
  of quDuration, quExactDuration, quCount:
    name

func cell*(q: Quantity, x: float): string =
  ## The figure in a table's cell (under `heading`).
  case q
  of quDistance:
    kmNumber(x)
  of quDuration:
    interval(x)
  of quExactDuration:
    exactInterval(x)
  of quHeight, quHeartRate, quCount:
    count(int64(round(x)))
  of quGradient, quSpeed:
    formatFloat(x, ffDecimal, 1)

func total*(q: Quantity, x: float): string =
  ## The figure on its own, with its unit (a total on the last line of a listing: `108.2km`).
  case q
  of quDistance:
    km(x)
  of quDuration:
    interval(x)
  of quExactDuration:
    exactInterval(x)
  of quHeight:
    count(int64(round(x))) & "m"
  of quGradient:
    formatFloat(x, ffDecimal, 1) & "%"
  of quSpeed:
    formatFloat(x, ffDecimal, 1) & "kmh"
  of quHeartRate:
    count(int64(round(x))) & "bpm"
  of quCount:
    count(int64(round(x)))

func endParser*(q: Quantity): EndParser =
  ## How an end of a range of the figure is read: with its unit (`40km`, `2h30m`, `500m`), or a plain number.
  case q
  of quDistance, quHeight: metresEnd
  of quDuration, quExactDuration: secondsEnd
  of quGradient, quSpeed, quHeartRate, quCount: numberEnd

func distanceFill(v, unit: string): Option[string] =
  fillUnits(v, unit, distanceUnitsBelow)

func timeFill(v, unit: string): Option[string] =
  fillUnits(v, unit, timeUnitsBelow)

type Fill* = object ## How a bare number of a range is given its unit (after asking).
  unit*: string ## the unit given when nothing says otherwise (`km`)
  add*: proc(v, unit: string): Option[string] {.nimcall, noSideEffect, raises: [].}
    ## the range with its units filled in (`ranges.fillUnits`)

func fill*(q: Quantity): Option[Fill] =
  ## The unit a bare number is given in a range of the figure; none: it has no unit (a number is just that).
  case q
  of quDistance:
    some(Fill(unit: "km", add: distanceFill))
  of quHeight:
    some(Fill(unit: "m", add: distanceFill))
  of quDuration:
    some(Fill(unit: "h", add: timeFill))
  of quExactDuration:
    some(Fill(unit: "m", add: timeFill)) # (a time to the second is short: a climb's)
  of quGradient, quSpeed, quHeartRate, quCount:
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
    "5.. (5% or more), 3..8, ..2 (up to 2%), 6~1"
  of quSpeed:
    "25.. (25kmh or more), 20..30, ..15 (up to 15kmh), 25~2"
  of quHeartRate:
    "140.. (140bpm or more), 120..150, ..130 (up to 130bpm), 140~5"
  of quCount:
    "3.. (3 or more), 2..5, ..1 (up to 1), 10~2"

func units*(q: Quantity): string =
  ## What the units of a range are, said after its forms ("" for none).
  case q
  of quDistance, quHeight: "units km and m"
  of quDuration, quExactDuration: "units d h m s, as printed"
  of quGradient: "in per cent, no unit"
  of quSpeed: "in kmh, no unit"
  of quHeartRate: "in bpm, no unit"
  of quCount: "a number, no unit"
