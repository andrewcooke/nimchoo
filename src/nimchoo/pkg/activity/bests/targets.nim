## The targets of the best times: the distances and the heights climbed that every ride's fastest stretch is found for,
## written once, here.  A ride's bests are worked out once, so after changing the targets the database is rebuilt.  Pure.

import std/[options, strutils]

{.push raises: [].}

type
  Measure* = enum ## what a target is an amount of
    msDistance
      ## the ride's distance (its running distance, `ride/finish.runningDistance`)
    msClimbed ## the height climbed (`altitude`'s, as the ride's ascent)

  Target* = enum
    ## in the order shown: the distances, then the heights, each the smaller first
    tg10km
    tg25km
    tg50km
    tg75km
    tg100km
    tg150km
    tgUp500m
    tgUp750m
    tgUp1000m
    tgUp1250m
    tgUp1500m

const targets: array[Target, tuple[measure: Measure, amountM: float]] = [
  tg10km: (msDistance, 10_000.0),
  tg25km: (msDistance, 25_000.0),
  tg50km: (msDistance, 50_000.0),
  tg75km: (msDistance, 75_000.0),
  tg100km: (msDistance, 100_000.0),
  tg150km: (msDistance, 150_000.0),
  tgUp500m: (msClimbed, 500.0),
  tgUp750m: (msClimbed, 750.0),
  tgUp1000m: (msClimbed, 1000.0),
  tgUp1250m: (msClimbed, 1250.0),
  tgUp1500m: (msClimbed, 1500.0),
]

func measure*(t: Target): Measure =
  targets[t].measure

func amountM*(t: Target): float =
  ## The amount, in metres.
  targets[t].amountM

func label*(t: Target): string =
  ## As shown and typed: "10km" for a distance, "+500m" for a height climbed.
  case t.measure
  of msDistance:
    $int(t.amountM / 1000) & "km"
  of msClimbed:
    "+" & $int(t.amountM) & "m"

func targetNamed*(text: string): Option[Target] =
  ## The target the text names by its label, case ignored; none if it names none.
  for t in Target:
    if cmpIgnoreCase(t.label, text) == 0:
      return some(t)
