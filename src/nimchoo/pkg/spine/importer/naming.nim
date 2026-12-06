## Naming the activities: each that has no name yet (null) gets its start place and its name from the places near its
## route (see names/activity.nim), kept on the activity as text.  Done at the end of `nch import`, so the names are
## decided in the run that imports; the first time (or after a migration) it names every activity.  If the names are
## needed and cannot be had it is a DownloadError: the activities named so far keep their names, the rest stay null.  With `--offline`
## the activities whose places are not in the cache are left null too, and counted (`left`), without an error.

import std/strformat
import ../../resource/db/statement
import ../../resource/db/store
import ../../../core/[errors, line]
import ../../library/ui/units
import ../../../core/markup
import ../../reference/names/activity
import ../../reference/names/countries
import ../../reference/names/lookup
import ../../library/profiling/profiling
import ./[route, track]

{.push raises: [].}

type
  GpsErrors* = object
    where*: string ## the file of the activity (else "activity N")
    searches*: int
      ## how many searches for a place were not made, the positions being too far apart

  Named* = object
    total*: int ## activities that had no name
    named*: int ## ... of which now have one
    startOnly*: int ## ... and only a start place
    nothing*: int ## ... and nothing to say
    left*: int
      ## ... and left without a name because `--offline` and the places round them are not in the cache (null: the next run
      ## that may use the network names them)
    gpsErrors*: seq[GpsErrors]
      ## activities with stretches left out of the search for a place along the route (bad GPS fixes)

func gpsErrorCount*(n: Named): int =
  ## The searches not made, in all.
  for e in n.gpsErrors:
    result += e.searches

func leftText*(n: Named): Line =
  ## What to say about activities left unnamed because of `--offline`: empty if there are none.
  if n.left > 0:
    ~"{n.left} left unnamed (`--offline`)"
  else:
    @[]

func detailText*(n: Named): string =
  ## "3 with a name, 2 with only a start place, 1 with neither; 2 GPS errors; 4 left unnamed (`--offline`)": what naming did,
  ## said alike on the screen, in the log and by `nch activities --rename`.
  result =
    fmt"{count(n.named)} with a name, {count(n.startOnly)} with only a start place, {count(n.nothing)} with neither"
  let gps = n.gpsErrorCount
  if gps > 0:
    result.add "; " & counted(gps, "GPS error", "GPS errors")
  if n.left > 0:
    result.add "; " & n.leftText.plainText

proc pending*(st: Store): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities not named yet, in the order they began.
  st.db.query(
    ActivityId, "select id from activity where name is null order by start_epoch, id"
  )

proc forgetNames*(st: Store, ids: seq[ActivityId]) {.raises: [StoreError].} =
  ## Forget the start place and the name of these activities (null), so that `ensureActivityNames` makes them again: after a
  ## landmark is added, or the rules change (`nch activities --rename`).
  st.db.execute(
    "update activity set start_place = null, name = null where id in (select value from json_each(:ids))",
    ids = jsonList(ids),
  )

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
    progress: proc(done, total: int) {.closure, raises: [].} = nil,
): Named {.raises: [StoreError, DownloadError].} =
  ## Name the activities that have no name yet (the place they started); `progress` is told how far it has got.
  let todo = pending(st)
  result.total = todo.len
  let routes = routeReader(st)
  for k, id in todo:
    var parts: seq[Part]
    timed "naming: read the route":
      parts = routes.partsOf(id)
    var got: ActivityNames
    try:
      got = nameActivity(names, parts)
    except OfflineError:
      inc result.left
      if progress != nil:
        progress(k + 1, todo.len)
      continue
    if got.gpsErrors > 0:
      let where = st.db.scalar(
        string,
        """select ifnull((select path from seen_file where file_id = a.file_id limit 1),
                              'activity ' || a.id) from activity a where a.id = :id""",
        id = id,
      )
      result.gpsErrors.add GpsErrors(where: where, searches: got.gpsErrors)
    timed "naming: write the name":
      st.db.execute(
        "update activity set start_place = :startPlace, name = :name where id = :id",
        startPlace = got.start,
        name = got.name,
        id = id,
      )
    if got.name.len > 0:
      inc result.named
    elif got.start.len > 0:
      inc result.startOnly
    else:
      inc result.nothing
    if progress != nil:
      progress(k + 1, todo.len)
