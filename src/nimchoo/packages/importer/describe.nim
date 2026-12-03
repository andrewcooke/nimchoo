## How an activity is said, wherever one is shown (the list, the climbs ...): like `__str__`.  The importer owns activities,
## so it says them; a command that shows one uses this and makes no format of its own.
##
##     2020-08-14 06:01  cycling  36.7km 1h41m  Providencia / Lo Barnechea and back
##     (verbose)  2020-08-14 06:01  cycling/road  36.7km 1h41m  Providencia / Lo Barnechea and back  /home/andrew/fit/x.fit
##
## The start (date and time), the sport (with the sub-sport if verbose), the distance, the active time, then where it
## started and what it is called, joined by " / " (and, if verbose, the path of the file it came from).  No space between
## a number and its unit.  `activityCells` gives the parts as the cells of a table (under `activityHeadings`: the units in the
## headings); `activityLine` one line, with the units.
## Pure.

import std/[options, times]
import ../fit/time
import ../ui/interval
import ../ui/units

{.push raises: [].}

type ActivityInfo* = object
  startT*: UnixTime
  sport*, subSport*: string ## "" if not recorded
  distanceM*: Option[float]
  activeS*: float
    ## worked out from the riding and its breaks (`active.nim`): always known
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

func whereText*(place, name: Option[string], noPositions = false): string =
  ## "Providencia / Lo Barnechea and back": the place it started and what it is called, whichever there are; "no GPS" if
  ## there is neither because the activity has no positions; "" if there is nothing to say.
  if place.isSome and name.isSome:
    place.get & " / " & name.get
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

proc dateTimeText*(startT: UnixTime, zone: Timezone): string =
  ## "2020-08-14 06:01", in the time zone.
  startT.toTime.inZone(zone).format("yyyy-MM-dd HH:mm")

const activityHeadings* = @["start", "sport", "distance/km", "active", "place / name"]
  ## the headings of the columns `activityCells` gives (and "path" if verbose)

proc activityCells*(a: ActivityInfo, zone: Timezone, verbose: bool): seq[string] =
  ## The parts of an activity as the cells of a table (`activityHeadings`): start, sport, distance (without its unit, as
  ## a table column carries its unit in its heading), active time, place / name; with the path last if verbose.
  result = @[
    dateTimeText(a.startT, zone),
    sportText(a.sport, a.subSport, verbose),
    if a.distanceM.isSome:
      kmNumber(a.distanceM.get)
    else:
      notRecorded,
    interval(a.activeS),
    whereText(a.place, a.name, a.noPositions),
  ]
  if verbose:
    result.add a.path

proc activityLine*(a: ActivityInfo, zone: Timezone, verbose = false): string =
  ## The activity on one line: "2020-08-14 06:01  cycling  36.7km 1h41m  Providencia / Lo Barnechea and back".
  let c = activityCells(a, zone, verbose)
  let distance =
    if a.distanceM.isSome:
      km(a.distanceM.get)
    else:
      notRecorded
  result = c[0] & "  " & c[1] & "  " & distance & " " & c[3]
  if c[4].len > 0:
    result.add "  " & c[4]
  if verbose and c[5].len > 0:
    result.add "  " & c[5]
