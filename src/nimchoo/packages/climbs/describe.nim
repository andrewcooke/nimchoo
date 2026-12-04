## How a climb is said, wherever one is shown (`nch climbs` ...): like `__str__`.  The climbs module owns
## climbs, so it says them; a command that shows one uses this and makes no format of its own.
##
##     Cerro San Luis₄  4 0.5km +89m 17.8%
##
## Its name (as shown, with the number among those that share it), its category, its length, its gain and its gradient.
## No space between a number and its unit.  `climbCells` gives the parts as the cells of a table, under `climbHeadings`: the
## units in the headings, the numbers bare (a table column carries its unit in its heading);
## Pure.

import std/[options, strutils]
import ../ui/units

{.push raises: [].}

type ClimbInfo* = object
  name*: string ## as shown ("Cerro San Luis₄"), cut to fit if need be by the caller
  category*: Option[string] ## "4", "3", "2", "1" or "HC"; none if too small to have one
  lengthM*, gainM*, gradient*: float ## metres, metres, percent

func gainText*(metres: float): string =
  ## "+89m".
  "+" & $int(metres + 0.5) & "m"

func gradientText*(percent: float): string =
  ## "17.8%".
  formatFloat(percent, ffDecimal, 1) & "%"

const climbHeadings* = @["climb", "cat", "length/km", "gain/m", "gradient/%"]
  ## the headings of the columns `climbCells` gives

func climbCells*(c: ClimbInfo): seq[string] =
  ## The parts of a climb as the cells of a table (`climbHeadings`): name, category, length, gain, gradient, the numbers
  ## without their units ("0.5", "+89", "17.8").
  @[
    c.name,
    c.category.get(notRecorded),
    kmNumber(c.lengthM),
    "+" & $int(c.gainM + 0.5),
    formatFloat(c.gradient, ffDecimal, 1),
  ]

func compactClimbCells*(c: ClimbInfo): seq[string] =
  ## The parts of a climb in fewer cells, for a table with no headings: name, category, and the length, gain and
  ## gradient together with their units ("Farellones₃", "HC", "14.5km/+1052m/7.2%").
  let numbers = climbCells(c)[2 .. 4]
  @[
    c.name,
    c.category.get(notRecorded),
    numbers[0] & "km/" & numbers[1] & "m/" & numbers[2] & "%",
  ]
