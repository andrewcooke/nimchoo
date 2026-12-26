## How a climb is said, wherever one is shown (`nch climbs` ...): like `__str__`.  The climbs module owns
## climbs, so it says them; a command that shows one uses this and makes no format of its own.
##
##     Cerro San Luis₄  4cat 0.5km +89m 17.8%
##
## Its name (as shown, with the number among those that share it), its category, its length, its gain and its gradient.
## No space between a number and its unit.  `climbCells` gives the parts as the cells of a table, under `climbHeadings`,
## each with its unit (as every table's cells are).  Pure.

import std/options
import ../../../core/line
import ../../library/ui/[quantity, units]
import ../altitude/rules

{.push raises: [].}

type ClimbInfo* = object
  name*: string ## as shown ("Cerro San Luis₄"), cut to fit if need be by the caller
  lengthM*, gainM*, gradient*: float ## metres, metres, percent

const climbHeadings* = @["climb", "category", "length", "gain", "gradient"]
  ## the headings of the columns `climbCells` gives

func climbCells*(c: ClimbInfo): seq[Line] =
  ## The parts of a climb as the cells of a table (`climbHeadings`): name, category, length, gain, gradient ("0.5km",
  ## "+89m", "17.8%").  The category is that of the gain ("4cat"), a dash if it is too small to have one.
  let category = categoryFor(c.gainM)
  @[
    plain(c.name),
    category.map(lineOf).get(plain(notRecorded)),
    lineOf(km(c.lengthM)),
    lineOf(climbed(c.gainM)),
    lineOf(written(quGradient, c.gradient)),
  ]
