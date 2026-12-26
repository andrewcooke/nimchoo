## What counts as a climb, written once: how steep, how much of a descent there may be in one, and its category by the
## height gained.  The climbs are found by these (`climbs/detect`), and a ride's fastest climb of each category
## (`bests/gains`).  A category is worked out from the gain wherever it is wanted, and kept nowhere.  Pure.

import std/[options, strutils]
import ../../../core/[line, markup]
import ../../library/ui/units

{.push raises: [].}

const
  minGradient* = 3.0 ## percent
  maxGradient* = 40.0 ## percent: steeper is an error in the data
  maxReversal* = 0.1 ## the descent allowed in a climb, as a fraction of its gain

type Category* = enum
  ## the category of a climb, the smallest first
  cat4
  cat3
  cat2
  cat1
  catHC ## hors catégorie

const
  leastGains*: array[Category, float] = [80.0, 160.0, 320.0, 640.0, 800.0]
    ## metres: the gain from which a climb is of each category, as strava has them
  numbers: array[Category, string] = ["4", "3", "2", "1", "H"]
  categoryUnit* = "cat"
    ## what follows the number of a category, as `km` does a distance's

func `$`*(c: Category): string =
  ## "3cat", "Hcat": as it is typed and written.
  numbers[c] & categoryUnit

func lineOf*(c: Category): Line =
  ## "3cat" as shown, its unit in `unit`.
  ~"{numbers[c]}<unit {categoryUnit}>"

func categoryFor*(gain: float): Option[Category] =
  ## The category of a climb of the gain (metres); none if it is too small to have one.
  for c, least in leastGains:
    if gain >= least:
      result = some(c)

func climbedAs*(gain: float): Line =
  ## "+160m·3cat": the gain of a climb (metres) and its category, if it is of one.
  let category = categoryFor(gain)
  if category.isSome:
    dotted(lineOf(climbed(gain)), lineOf(category.get))
  else:
    lineOf(climbed(gain))

func categoryNamed*(text: string): Option[Category] =
  ## The category the text names, case ignored: as it is written ("3cat", "Hcat"), or "HC".
  if cmpIgnoreCase(text, "HC") == 0:
    return some(catHC)
  for c in Category:
    if cmpIgnoreCase(text, $c) == 0:
      return some(c)

func categoryNames*(): seq[string] =
  ## The categories as they are typed, the biggest first.
  for c in countdown(Category.high, Category.low):
    result.add $c
