## Naming the activities: each that has no name yet (null) gets its start place and its name from the places near its
## route (see activity.nim), kept on the activity as text (the importer's `named.nim` writes it).  Done after every `nch
## import` (a contribution to `importer/after`, `imported.nim`), so the names are decided in the run that imports; the
## first time (or after a migration) it names every activity.  An activity whose places cannot be had is left null, for
## a later run, and counted, and the others are named all the same: with `--no-network`, those whose places are not in
## the cache (`left`); else those whose places could not be downloaded (`unreached`).

import std/[math, options, strformat, strutils, times]
import ../../../core/[errors, line, markup]
import ../../library/profiling/profiling
import ../../library/time/time
import ../../library/ui/units
import ../../library/zoneinfo/zoneinfo
import ../../resource/db/[statement, store]
import ../../spine/importer/[named, route]
import ../../spine/series/stored
import ../roads/roads
import ./[activity, countries, lookup]

{.push raises: [].}

type
  GpsErrors* = object
    where*: string ## the file of the activity (else when it started)
    searches*: int
      ## how many searches for a place were not made, the positions being too far apart

  Named* = object
    total*: int ## activities that had no name
    named*: int ## ... of which now have one
    startOnly*: int ## ... and only a start place
    nothing*: int ## ... and nothing to say
    left*: int
      ## ... and left without a name because `--no-network` and the places round them are not in the cache (null: the
      ## next run that may use the network names them)
    unreached*: seq[string]
      ## ... and left without a name because their places could not be had: why, for each (null: the next run tries
      ## again)
    gpsErrors*: seq[GpsErrors]
      ## activities with stretches left out of the search for a place along the route (bad GPS fixes)
    zones*: Zoned ## their time zones

  ZoneClash* = object
    ## An activity whose file gives a zone other than the one of the places near its start.
    where*: string ## as `GpsErrors.where`
    start*: UnixTime ## when it started
    file*, places*: int ## the offsets (seconds east of UTC)
    zone*: string ## the places' zone

  Zoned* = object
    ## What naming found of the activities' time zones (`activity.zoneOf`).
    clashes*: seq[ZoneClash]
    noZone*: int
      ## activities with positions but no zone near their start: they keep their files'
    noRules*: seq[string]
      ## zones whose rules this computer does not have (none at all: `Zones.hasRules`): their activities keep their
      ## files'

func gpsErrorCount*(n: Named): int =
  ## The searches not made, in all.
  for e in n.gpsErrors:
    result += e.searches

func unnamedLines*(n: Named): seq[Line] =
  ## What to say of the activities left unnamed (warnings): because of `--no-network`, and because a download failed.
  if n.left > 0:
    let rides = counted(n.left, "activity", "activities")
    result.add ~"{rides} left unnamed (`--no-network`)"
  if n.unreached.len > 0:
    let rides = counted(n.unreached.len, "activity", "activities")
    result.add ~"{rides} left unnamed: {n.unreached[0]} (the next run tries again)"

func detailText*(n: Named): string =
  ## How the activities were named, for the log: "3 with a name, 2 with only a start place, 1 with neither; 2 GPS
  ## errors".
  result =
    fmt"{count(n.named)} with a name, {count(n.startOnly)} with only a start place, {count(n.nothing)} with neither"
  let gps = n.gpsErrorCount
  if gps > 0:
    result.add "; " & counted(gps, "GPS error", "GPS errors")

func quarterHour(s: int): int =
  ## An offset to the nearest quarter of an hour: every zone is a whole number of them from UTC, and a device's clock
  ## can be seconds out (a ride's file gives -4h00m30s).
  int(round(s / 900)) * 900

proc whereOf(st: Store, id: ActivityId): string {.raises: [StoreError].} =
  ## The file of an activity, else when it started, for a line of the log.
  st.db.scalar(
    string,
    """select ifnull((select path from seen_file where file_id = a.file_id limit 1),
                     strftime('the activity of %Y-%m-%d %H:%M', a.start_epoch, 'unixepoch', 'localtime'))
       from activity a where a.id = :id""",
    id = id,
  )

func offsetText*(s: int): string =
  ## "UTC-4", "UTC+5:30", "UTC": an offset as zones are named.
  if s == 0:
    return "UTC"
  let a = abs(s)
  result = "UTC" & (if s < 0: "-" else: "+") & $(a div 3600)
  if a mod 3600 != 0:
    result.add ":" & align($(a mod 3600 div 60), 2, '0')
    if a mod 60 != 0:
      result.add ":" & align($(a mod 60), 2, '0')

proc clashTexts*(clashes: seq[ZoneClash], zone: Timezone): seq[string] =
  ## What to say of the clashes, one line for those with the same offsets and zone (a device whose clock was set wrong
  ## gives the same clash in file after file), in order of the first of each: "PATH  the file gives UTC-5:00:30, the
  ## places near its start America/Santiago (UTC-4): UTC-4 is used" for one; "85 activities of 2020-09-01..2021-03-30:
  ## their files give UTC-4:00:30, the places near their start America/Santiago (UTC-3): UTC-3 is used" for several
  ## (their days in `zone`).
  var groups: seq[seq[ZoneClash]]
  for c in clashes:
    var found = false
    for g in groups.mitems:
      if (g[0].file, g[0].places, g[0].zone) == (c.file, c.places, c.zone):
        g.add c
        found = true
        break
    if not found:
      groups.add @[c]
  for g in groups:
    let c = g[0]
    let used = offsetText(c.places)
    if g.len == 1:
      result.add c.where & "  the file gives " & offsetText(c.file) &
        ", the places near its start " & c.zone & " (" & used & "): " & used & " is used"
    else:
      var first = c.start
      var last = c.start
      for x in g:
        first = min(first, x.start)
        last = max(last, x.start)
      proc day(t: UnixTime): string =
        t.toTime.inZone(zone).format("yyyy-MM-dd")

      result.add fmt"{g.len} activities of {day(first)}..{day(last)}: their files give " &
        offsetText(c.file) & ", the places near their start " & c.zone & " (" & used &
        "): " & used & " is used"

type RouteReader = object
  ## the route of one activity after another (`partsOf`), its statement made once
  st: Store
  stmt: Stmt

proc routeReader(st: Store): RouteReader {.raises: [StoreError].} =
  RouteReader(
    st: st,
    stmt: prepareStmt(st.db, "select AsBinary(geom) from route where activity_id = ?"),
  )

proc partsOf(r: RouteReader, id: ActivityId): seq[Part] {.raises: [StoreError].} =
  ## The route of the activity, as the namer takes it: the stored geometry (one blob, not a row for each position); for
  ## an activity with no route (no stretch had two points), its positions.
  r.stmt.bindInt(1, id)
  if r.stmt.nextRow():
    result = routeParts(r.stmt.blobAt(0))
  r.stmt.rewind()
  if result.len == 0:
    var lons, lats: seq[float]
    for c in readPositions(r.st.db, id):
      lons.add c.lon
      lats.add c.lat
    result.add (lons, lats)

proc routeOf*(st: Store, id: ActivityId): seq[Part] {.raises: [StoreError].} =
  ## The route of one activity, as the namer takes it (its point of return: `names/activity.pointOfReturn`).
  routeReader(st).partsOf(id)

proc ensureActivityNames*(
    st: Store,
    names: Names,
    roads: Roads,
    zones: var Zones,
    progress: proc(done, total: int) {.closure, raises: [].} = nil,
): Named {.raises: [StoreError].} =
  ## Name the activities that have no name yet (the place they started), with their time zones (from the places near
  ## their start, their offsets from the rules in `zones`); `progress` is told how far it has got.
  let todo = pending(st)
  result.total = todo.len
  let routes = routeReader(st)
  for k, id in todo:
    var parts: seq[Part]
    timed "naming: read the route":
      parts = routes.partsOf(id)
    var got: ActivityNames
    try:
      got = nameActivity(names, roads, parts)
    except OfflineError:
      inc result.left
      if progress != nil:
        progress(k + 1, todo.len)
      continue
    except DownloadError as e:
      result.unreached.add e.msg
      if progress != nil:
        progress(k + 1, todo.len)
      continue
    if got.gpsErrors > 0:
      result.gpsErrors.add GpsErrors(where: whereOf(st, id), searches: got.gpsErrors)
    var zoneOffset = none(int)
    if parts.len > 0 and parts[0].lons.len > 0:
      let (start, file) = startAndFileOffset(st, id)
      if got.zone.isNone:
        inc result.zones.noZone
      else:
        let zone = got.zone.get
        zoneOffset = zones.offsetAt(zone, start)
        if zoneOffset.isNone:
          if zone notin result.zones.noRules:
            result.zones.noRules.add zone
        elif file.isSome and quarterHour(file.get) != zoneOffset.get:
          result.zones.clashes.add ZoneClash(
            where: whereOf(st, id),
            start: start,
            file: file.get,
            places: zoneOffset.get,
            zone: zone,
          )
    timed "naming: write the name":
      st.writeName(id, got.start, got.name, got.zone, zoneOffset)
    if got.name.len > 0:
      inc result.named
    elif got.start.len > 0:
      inc result.startOnly
    else:
      inc result.nothing
    if progress != nil:
      progress(k + 1, todo.len)
