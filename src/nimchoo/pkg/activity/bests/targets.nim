## The targets of the best times: the distances that every ride's fastest stretch is found for, and the heights gained,
## which are those of the categories of climb (`altitude/rules`: so a ride's best is its fastest climb of the category's
## height).  Written once, here.  A ride's bests are worked out once, so after changing the targets the database is
## rebuilt.  Pure.

import std/[options, strutils]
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

  Amount = tuple[measure: Measure, amountM: float, category: Option[string]]
    ## the category: of a climb of the gain

func distance(km: float): Amount =
  (msDistance, km * 1000, none(string))

func gain(k: int): Amount =
  (msGain, categories[k][0], some(categories[k][1]))

const targets: array[Target, Amount] = [
  tg10km: distance(10),
  tg25km: distance(25),
  tg50km: distance(50),
  tg75km: distance(75),
  tg100km: distance(100),
  tg150km: distance(150),
  tgCat4: gain(0),
  tgCat3: gain(1),
  tgCat2: gain(2),
  tgCat1: gain(3),
  tgCatHC: gain(4),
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

func shown*(t: Target): string =
  ## As shown: the label, and for a gain the category of a climb of that height, "+160m (3)".
  let category = targets[t].category
  if category.isSome:
    t.label & " (" & category.get & ")"
  else:
    t.label

func targetNamed*(text: string): Option[Target] =
  ## The target the text names by its label, case ignored; none if it names none.
  for t in Target:
    if cmpIgnoreCase(t.label, text) == 0:
      return some(t)
