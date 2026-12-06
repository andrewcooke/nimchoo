## How an effort's places are written: "3/40", and the medals of the first three places, gold, silver and
## bronze (as on Strava), in the theme's styles of those names (a background).  Pure.

import std/options
import ../../../core/line
import ./ranks

{.push raises: [].}

type Medal* = enum
  mdGold = "gold"
  mdSilver = "silver"
  mdBronze = "bronze"

const medalAmong* = 3
  ## a place wins a medal only among at least this many efforts (the first ride over a segment is always 1 of 1)

func style*(m: Medal): StyleName =
  ## The theme's style of the medal: its name.
  StyleName($m)

func medal*(p: Place): Option[Medal] =
  ## The medal of a place, if it has one.
  if p.total >= medalAmong and p.rank in 1 .. 3:
    some(Medal(p.rank - 1))
  else:
    none(Medal)

func placeText*(p: Place): string =
  ## "3/40".
  $p.rank & "/" & $p.total
