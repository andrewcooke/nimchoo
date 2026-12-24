## Naming the climbs: for each that has no name yet, the landmark that holds its top; else the road along half of it or
## more, if that is named after a pass ("Cuesta Barriga"); else a name from the places near its route; failing that, that
## road whatever it is called ("Camino Al Alfalfal"), and failing that what it is in or near
## (`sectors/lastresort`); and keep it on the sector (as text).  Done after `ensureClimbs`, when a command wants the
## names.  A climb whose places or roads cannot be had (`--no-network`, or a download that failed) is left without a name,
## for a later run, and the others are named all the same.

import std/[options, strformat]
import ../../../core/[errors, globals, line, logfile, markup]
import ../../library/geo/[box, geo]
import ../../library/ui/units
import ../../resource/db/[statement, store]
import ../../reference/names/[climb, countries, landmarks, open, passroad]
import ../../reference/roads/roads
import ../sectors/[edit, lastresort, match, routes]

{.push raises: [].}

type Named* = object
  named*: int ## sectors given a name
  left*: int
    ## sectors left without a name (null) because `--no-network` and the places near them are not in the cache
  damaged*: seq[int64]
    ## sectors whose route cannot be read: left without a name (null), so that they are tried again
  unreached*: seq[string]
    ## sectors left without a name (null) because their places or roads could not be had: why, for each

proc nameless(st: Store, only: Option[int64]): seq[int64] {.raises: [StoreError].} =
  if only.isSome:
    st.db.query(
      int64,
      "select s.id from sector s join climb c on c.sector_id = s.id where s.name is null and s.id = :id",
      id = only.get,
    )
  else:
    st.db.query(
      int64,
      "select s.id from sector s join climb c on c.sector_id = s.id where s.name is null order by s.id",
    )

const
  alongM = 20.0 ## a road this near the route lies along it
  roadShare = 0.5 ## a road along this share of the climb, or more, names it
  marginM = 100.0 ## round the route, for the roads to have

proc roadAlong(
    st: Store, r: Roads, route: Path
): Option[string] {.raises: [StoreError, DownloadError].} =
  ## The road along most of the climb, if it lies along `roadShare` of it or more.
  var line: seq[LonLat]
  var lengthM = 0.0
  for i in 0 ..< route.len:
    line.add (route.lon[i], route.lat[i])
    if i > 0:
      lengthM +=
        haversine(route.lon[i - 1], route.lat[i - 1], route.lon[i], route.lat[i])
  r.ensureRoads(widened(route.lon, route.lat, marginM))
  let along = st.roadsAlong(line, alongM)
  if along.len > 0 and along[0].metres >= roadShare * lengthM:
    return some(along[0].name)

proc nameOne(
    st: Store, names: Names, r: Roads, route: Path
): string {.raises: [StoreError, DownloadError].} =
  ## The climb's name.
  let own = landmarkAt(st, route.lon[^1], route.lat[^1])
  if own.isSome: # (even offline: it is not a download)
    return own.get.landmark.name
  let road = roadAlong(st, r, route)
  if road.isSome and road.get.isPassRoad:
    return road.get
  let pick = nameClimb(names, route.lon, route.lat)
  if pick.isSome:
    return pick.get.name
  if road.isSome:
    return road.get
  lastResortName(st, r, names, route)

proc ensureSectorNames*(
    st: Store, names: Names, r: Roads, only = none(int64)
): Named {.raises: [StoreError].} =
  ## Name the sectors that have no name yet (a null name): all of them, or `only` that one (`--edit NAME --auto`, which
  ## touches no other).  Those whose places or roads cannot be had stay null (`left`, `unreached`).
  for id in nameless(st, only):
    let route = tryRoute(st, id)
    if route.isNone:
      result.damaged.add id
      continue
    var name: string
    try:
      name = nameOne(st, names, r, route.get)
    except OfflineError:
      inc result.left
      continue
    except DownloadError as e:
      result.unreached.add e.msg
      continue
    setFoundName(st, id, name)
    inc result.named

func damagedText(n: Named): string =
  ## What to say about climbs that were not named because their route cannot be read.
  let climbs = counted(n.damaged.len, "climb has", "climbs have")
  let was = if n.damaged.len == 1: "was" else: "were"
  fmt"{climbs} a route that cannot be read (damaged data) and {was} not named"

proc nameClimbs*(
    g: Globals,
    st: Store,
    command: string,
    say: proc(line: Line) {.closure, raises: [].},
    only = none(int64),
): Named {.raises: [StoreError].} =
  ## Name the climbs that have no name yet, as `command` (what the log calls it): the names for the places are opened
  ## (`openNames`: the cache, `--no-network`, the downloads told in the log and, through `say`, on the screen) and the climbs
  ## are named.  What could not be done (no cache directory, offline, a download that failed, a damaged route) is a
  ## warning to `say` and the log,
  ## and the climbs wait for a later run; what was done the caller says (a step's report, an edit's line).  Used by `nch
  ## climbs` and by the import, and for `only` one climb by `--edit NAME --auto`.
  let names = openNames(g, st, command, say)
  let r = openRoads(g, st, command, say)
  var named: Named
  if names.isSome and r.isSome:
    named = ensureSectorNames(st, names.get, r.get, only)
  else:
    named.left = nameless(st, only).len
  if named.damaged.len > 0:
    say warnLine(damagedText(named))
    g.log.log(lvWarn, command, leAdvisory, damagedText(named))
  if named.unreached.len > 0:
    let climbs = counted(named.unreached.len, "climb", "climbs")
    let why = ~"{climbs} left unnamed: {named.unreached[0]} (the next run tries again)"
    say warnLine(why)
    g.log.log(lvWarn, command, leAdvisory, why.plainText)
  if named.left > 0:
    let climbs = counted(named.left, "climb", "climbs")
    let them = if named.left == 1: "it" else: "them"
    let why =
      if names.isNone or r.isNone:
        ~"{climbs} left unnamed: there is no cache directory to keep the names of places in"
      else:
        ~"{climbs} left unnamed (`--no-network`; the next run that may use the network names {them})"
    say warnLine(why)
    g.log.log(lvWarn, command, leAdvisory, why.plainText)
  named
