## How an activity is said, wherever one is shown (the list, the climbs ...): like `__str__`.  The importer owns
## activities, so it says them; a command that shows one uses this and makes no format of its own.
##
##     2020-08-14 06:01-07:42 (cycling) Providencia / Lo Barnechea and back
##     2020-08-14 22:10-01:30+1 (cycling) Providencia / around Recoleta
##
## `activityLine` says which activity: when it started and ended (the days after the start's day, as in a timetable, if
## it ended on a later one), the sport (none if not recorded), then where it started and what it is called, joined by "
## / ".  `activityCells` gives more, as the cells of a table (under `activityHeadings`): the start, the sport (with the
## sub-sport if verbose), where, and if verbose the path (a listing puts its figures between the sport and where).
## Pure.

import std/[options, times]
import ../../library/time/time
import ../../library/ui/units

{.push raises: [].}

type ActivityInfo* = object
  startT*, endT*: UnixTime ## the first record and the last
  sport*, subSport*: string ## "" if not recorded
  place*: Option[string] ## where it started (none if not known)
  name*: Option[string] ## what it is called (none if nothing)
  path*: string ## where the file was imported from (shown if verbose)
  noPositions*: bool
    ## it has no positions: "no GPS" is said where the place and name would be

const noGps* = "no GPS" ## said of an activity with no positions

func sportText*(sport, subSport: string, verbose: bool): string =
  ## "cycling"; verbose: "cycling/road", the sub-sport only if it says something (not empty, not "generic");
  ## "-" if no sport is recorded.
  let s = if sport.len > 0: sport else: notRecorded
  if verbose and subSport.len > 0 and subSport != "generic":
    s & "/" & subSport
  else:
    s

const whereSep = " / " ## between the place and the name

func whereSql*(place, name: string): string =
  ## `whereText` in SQL, without "no GPS" (`place` and `name` are its columns): what `nch activities --names` searches.
  "(case when nullif(" & place & ", '') is not null and nullif(" & name &
    ", '') is not null then " & place & " || '" & whereSep & "' || " & name &
    " else coalesce(nullif(" & place & ", ''), nullif(" & name & ", ''), '') end)"

func whereText*(place, name: Option[string], noPositions = false): string =
  ## "Providencia / Lo Barnechea and back": the place it started and what it is called, whichever there are; "no GPS" if
  ## there is neither because the activity has no positions; "" if there is nothing to say.
  if place.isSome and name.isSome:
    place.get & whereSep & name.get
  elif place.isSome:
    place.get
  elif name.isSome:
    name.get
  elif noPositions:
    noGps
  else:
    ""

proc dateText*(t: UnixTime, zone: Timezone): string =
  ## "2020-08-14": the day, in the time zone.
  t.toTime.inZone(zone).format("yyyy-MM-dd")

proc dayText*(startT: UnixTime, zone: Timezone): string =
  ## "2020-08-14", in the time zone.
  startT.toTime.inZone(zone).format("yyyy-MM-dd")

proc dateTimeText*(startT: UnixTime, zone: Timezone): string =
  ## "2020-08-14 06:01", in the time zone.
  startT.toTime.inZone(zone).format("yyyy-MM-dd HH:mm")

const activityHeadings* = @["start", "sport", "from"]
  ## the headings of the columns `activityCells` gives (and "path" if verbose)

proc activityCells*(a: ActivityInfo, zone: Timezone, verbose: bool): seq[string] =
  ## The parts of an activity as the cells of a table (`activityHeadings`): start, sport, from (the place and the name);
  ## with the path last if verbose.
  result = @[
    dateTimeText(a.startT, zone),
    sportText(a.sport, a.subSport, verbose),
    whereText(a.place, a.name, a.noPositions),
  ]
  if verbose:
    result.add a.path

proc daysLater(startT, endT: UnixTime, zone: Timezone): int =
  ## How many days after the start's day (in the time zone) the end's day is.
  proc day(t: UnixTime): Time =
    let z = t.toTime.inZone(zone)
    dateTime(z.year, z.month, z.monthday, zone = utc()).toTime

  int((day(endT) - day(startT)).inDays)

proc activityShort*(a: ActivityInfo, zone: Timezone): string =
  ## The activity where there is little room: when it started, and where, "2020-08-14 06:01 Providencia / Lo Barnechea
  ## and back".
  result = dateTimeText(a.startT, zone)
  let where = whereText(a.place, a.name, a.noPositions)
  if where.len > 0:
    result.add " " & where

proc activityLine*(a: ActivityInfo, zone: Timezone): string =
  ## The activity on one line: "2020-08-14 06:01-07:42 (cycling) Providencia / Lo Barnechea and back"; an end on a later
  ## day has the days after it, "22:10-01:30+1".
  result =
    dateTimeText(a.startT, zone) & "-" & a.endT.toTime.inZone(zone).format("HH:mm")
  let later = daysLater(a.startT, a.endT, zone)
  if later > 0:
    result.add "+" & $later
  if a.sport.len > 0:
    result.add " (" & a.sport & ")"
  let where = whereText(a.place, a.name, a.noPositions)
  if where.len > 0:
    result.add " " & where
