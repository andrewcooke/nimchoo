## What counts as a climb, written once: how steep, how much of a descent there may be in one, and its category by the height
## gained.  The climbs are found by these (`climbs/detect`), and a ride's fastest climb of each category (`bests/gains`).
## Pure.

import std/options

{.push raises: [].}

const
  minGradient* = 3.0 ## percent
  maxGradient* = 40.0 ## percent: steeper is an error in the data
  maxReversal* = 0.1 ## the descent allowed in a climb, as a fraction of its gain
  categories* = [(80.0, "4"), (160.0, "3"), (320.0, "2"), (640.0, "1"), (800.0, "HC")]

const categoryNames* = block:
  ## The categories as the database has them, the biggest first (made from `categories`: one list).
  var names: array[categories.len, string]
  for i, (_, name) in categories:
    names[categories.high - i] = name
  names

func categoryFor*(gain: float): Option[string] =
  ## By the gain, as strava does: 80 m is a 4, 160 a 3, 320 a 2, 640 a 1 and 800 hors catégorie.
  for (height, name) in categories:
    if gain >= height:
      result = some(name)
