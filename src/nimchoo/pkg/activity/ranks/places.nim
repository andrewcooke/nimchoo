## How places are written: "3/40", the medals of the first three, gold, silver and bronze (as on Strava), in the
## theme's styles of those names (a background), and a tally of them, for a headline ("3: 1 gold, 2 bronze").  Pure.

import std/[options, strutils]
import ../../../core/[line, markup]
import ../../library/ui/units
import ./ranks

{.push raises: [].}

type Medal* = enum
  mdGold = "gold"
  mdSilver = "silver"
  mdBronze = "bronze"

const medalAmong* = 3
  ## a place wins a medal only among at least this many figures (the first ride over a sector is always 1 of 1)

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

func placeCell*(p: Option[Place]): Line =
  ## A place in a table: "3/40", in its medal's style if it has one; `notRecorded` for none.
  if p.isNone:
    return plain(notRecorded)
  let m = p.get.medal
  if m.isSome:
    ~"<{m.get} {placeText(p.get)}>"
  else:
    plain(placeText(p.get))

func best*[G](s: Standing[G]): Option[Medal] =
  ## The best medal of the figure, of any of its places.
  for p in s.places:
    if p.isSome:
      let m = p.get.medal
      if m.isSome and (result.isNone or m.get < result.get):
        result = m

func tally*[G](standings: openArray[Standing[G]], parts: seq[string] = @[]): Line =
  ## "3: 1 gold, 2 bronze": how many figures, and their best medals; with `parts`, what they are, "3 (1 climb, 2
  ## segments): ...".
  var counts: array[Medal, int]
  for s in standings:
    let m = s.best
    if m.isSome:
      inc counts[m.get]
  result = plain($standings.len)
  if parts.len > 0:
    result.add plain(" (" & parts.join(", ") & ")")
  var first = true
  for m in Medal:
    if counts[m] > 0:
      result.add if first:
        ~": "
      else:
        ~", "
      result.add ~"<{m} {counts[m]} {m}>"
      first = false
  if first:
    result.add ~": <hide no medals>"
