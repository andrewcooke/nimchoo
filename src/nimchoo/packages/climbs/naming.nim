## Naming the segments: for each that has no name yet, ask the names module for a name from the places
## near its route, and keep it on the segment (as text).  Done after `ensureClimbs`, when a command wants the
## names.  If the names cannot be had (no network) it is a DownloadError and the command stops.

import std/[options, strformat, strutils]
import ../db/statement
import ../db/store
import ../../core/[errors, globals, line, logfile]
import ../names/climb
import ../names/climbpick
import ../names/countries
import ../names/open
import ../ui/units
import ../../core/markup
import ./[match, ordinal, routes]

{.push raises: [].}

type Named* = object
  named*, nothing*: int ## segments given a name, and those looked at that have none near
  left*: int
    ## segments left without a name (null) because `--offline` and the places near them are not in the cache
  damaged*: seq[int64]
    ## segments whose route cannot be read: left without a name (null), so that they are tried again, not marked as
    ## having none near

proc nameless(st: Store, only: Option[int64]): seq[int64] {.raises: [StoreError].} =
  if only.isSome:
    st.db.query(
      int64,
      "select s.id from segment s join climb c on c.segment_id = s.id where s.name is null and s.id = :id",
      id = only.get,
    )
  else:
    st.db.query(
      int64,
      "select s.id from segment s join climb c on c.segment_id = s.id where s.name is null order by s.id",
    )

proc ensureSegmentNames*(
    st: Store, names: Names, only = none(int64)
): Named {.raises: [StoreError, DownloadError].} =
  ## Name the segments that have no name yet (a null name; "" is a segment looked at that has none near): all of them, or
  ## `only` that one (`--edit NAME --auto`, which touches no other).  If the names are needed and cannot be had, a
  ## DownloadError: the segments named so far keep their names and the rest stay null.
  for id in nameless(st, only):
    let route = tryRoute(st, id)
    if route.isNone:
      result.damaged.add id
      continue
    var pick: Option[Pick]
    try:
      pick = nameClimb(names, route.get.lon, route.get.lat)
    except OfflineError:
      inc result.left
      continue
    if pick.isSome:
      st.db.execute(
        "update segment set name = :name where id = :id", name = pick.get.name, id = id
      )
      assignNumber(st, id)
      inc result.named
    else:
      st.db.execute("update segment set name = '' where id = :id", id = id)
      assignNumber(st, id)
      inc result.nothing

func damagedText(n: Named): string =
  ## What to say about climbs that were not named because their route cannot be read.
  let climbs = counted(n.damaged.len, "climb has", "climbs have")
  let was = if n.damaged.len == 1: "was" else: "were"
  fmt"{climbs} a route that cannot be read (damaged data) and {was} not named: {n.damaged.join("", "")}"

proc nameClimbs*(
    g: Globals,
    st: Store,
    command: string,
    say: proc(line: Line) {.closure, raises: [].},
    only = none(int64),
): Named {.raises: [StoreError, DownloadError].} =
  ## Name the climbs that have no name yet, as `command` (what the log calls it): the names for the places are opened
  ## (`openNames`: the cache, `--offline`, the downloads told in the log and, through `say`, on the screen) and the climbs
  ## are named.  What could not be done (no cache directory, offline, a damaged route) is a warning to `say` and the log,
  ## and the climbs wait for a later run; what was done goes to the log.  Used by `nch climbs` and by the import, and for
  ## `only` one climb by `--edit NAME --auto`.
  let names = openNames(g, st, command, say)
  var named: Named
  if names.isSome:
    named = ensureSegmentNames(st, names.get, only)
  else:
    named.left = nameless(st, only).len
  if named.damaged.len > 0:
    say warnLine(damagedText(named))
    g.log.log(lvWarn, command, leAdvisory, damagedText(named))
  if named.left > 0:
    let climbs = counted(named.left, "climb", "climbs")
    let them = if named.left == 1: "it" else: "them"
    let why =
      if names.isNone:
        ~"{climbs} left unnamed: there is no cache directory to keep the names of places in"
      else:
        ~"{climbs} left unnamed (`--offline`; the next run that may use the network names {them})"
    say warnLine(why)
    g.log.log(lvWarn, command, leAdvisory, why.plainText)
  if named.named + named.nothing > 0:
    let namedClimbs = counted(named.named, "climb", "climbs")
    g.log.log(
      lvInfo,
      command,
      leDone,
      fmt"named {namedClimbs} ({count(named.nothing)} with no name near)",
    )
  named
