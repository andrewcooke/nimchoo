## How an effort's time and places are written: "9:12", "3/40", and the medals of the first three places, gold, silver and
## bronze (as on Strava), in the theme's styles of those names (a background).  Pure.

import std/[options, strformat]
import ../../core/line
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

func duration*(seconds: float): string =
  ## "9:12", "1:02:03" (to the second).
  let total = int(seconds + 0.5)
  let h = total div 3600
  let m = (total mod 3600) div 60
  let s = total mod 60
  if h > 0:
    fmt"{h}:{m:02}:{s:02}"
  else:
    fmt"{m}:{s:02}"
