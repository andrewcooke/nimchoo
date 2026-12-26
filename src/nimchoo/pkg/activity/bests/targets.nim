## The targets of the best times: the distances that every ride's fastest stretch is found for, and the heights gained,
## which are those of the categories of climb (`altitude/rules`: so a ride's best is its fastest climb of the category's
## height).  Written once, here.  A ride's bests are worked out once, so after changing the targets the database is
## rebuilt.  Pure.

import std/[options, strutils]
import ../../../core/line
import ../../library/ui/[interval, quantity]
import ../altitude/rules

{.push raises: [].}

type
  Measure* = enum ## what a target is an amount of
    msDistance
      ## the ride's distance (its running distance, `ride/finish.runningDistance`)
    msGain ## the height gained, from the start to the end of a climb

  Target* = enum
    ## in the order shown: the distances, then the gains (by the climb's category), each the smaller first
    tg10km
    tg25km
    tg50km
    tg75km
    tg100km
    tg150km
    tgCat4
    tgCat3
    tgCat2
    tgCat1
    tgCatHC

  Reach = tuple[measure: Measure, amountM: float]

func distance(km: float): Reach =
  (msDistance, km * 1000)

func gain(c: Category): Reach =
  (msGain, leastGains[c])

const targets: array[Target, Reach] = [
  tg10km: distance(10),
  tg25km: distance(25),
  tg50km: distance(50),
  tg75km: distance(75),
  tg100km: distance(100),
  tg150km: distance(150),
  tgCat4: gain(cat4),
  tgCat3: gain(cat3),
  tgCat2: gain(cat2),
  tgCat1: gain(cat1),
  tgCatHC: gain(catHC),
]

func measure*(t: Target): Measure =
  targets[t].measure

func amountM*(t: Target): float =
  ## The amount, in metres.
  targets[t].amountM

func label*(t: Target): string =
  ## As typed: "10km" for a distance, "+160m" for a gain.
  case t.measure
  of msDistance:
    $int(t.amountM / 1000) & "km"
  of msGain:
    "+" & $int(t.amountM) & "m"

func shown*(t: Target): Line =
  ## As shown: "10km" for a distance, and a gain with the category of a climb of that height, "+160m·3cat".
  case t.measure
  of msDistance:
    lineOf(Amount(t.label))
  of msGain:
    climbedAs(t.amountM)

func timeShown*(t: Target, elapsed: float): Line =
  ## A time over the target (seconds): with the average speed over a distance, "12m51s@46.7kmh"; up a climb alone, "10m47s",
  ## as how long the climb was is not known.
  case t.measure
  of msDistance:
    timeOver(t.amountM, elapsed)
  of msGain:
    lineOf(exactInterval(elapsed))

func category(t: Target): Option[Category] =
  ## Of a climb of the gain; none of a distance.
  case t.measure
  of msDistance:
    none(Category)
  of msGain:
    categoryFor(t.amountM)

func targetNames*(): seq[string] =
  ## What a target may be typed as, each of them: the labels, then the categories of the gains ("3cat" is "+160m").
  for t in Target:
    result.add t.label
  for t in Target:
    if t.category.isSome:
      result.add $t.category.get

func targetNamed*(text: string): Option[Target] =
  ## The target the text names, case ignored: by its label, or its category ("3cat", "HC"); none if it names none.
  let category = categoryNamed(text)
  for t in Target:
    if cmpIgnoreCase(t.label, text) == 0 or category.isSome and category == t.category:
      return some(t)
