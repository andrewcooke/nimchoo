## What `nch landmarks` needs of the activities (`names/rides`): the point of return of the selected ride, and naming
## again the rides that pass near a new landmark.

import std/options
import ../../../core/[errors, extension, globals, ids, markup]
import ../../resource/db/statement
import ../../library/geo/position
import ../../spine/importer/naming
import ../../reference/names/[activity, rides]
import ../../spine/selection/selection
import ../../spine/user/session
import ./[criteria, rename, request, subject]

{.push raises: [].}

proc pointOfReturn(st: Session): Returned {.nimcall, raises: [StoreError].} =
  let ids = selectedIds(st)
  if ids.len != 1:
    return Returned(
      kind: rkNone,
      why: ~"`return` needs one selected activity, and there are {ids.len} (see `nch activities`)",
    )
  let parts = routeOf(st.store, ids[0])
  if parts.len == 0 or parts[0].lons.len == 0:
    return Returned(
      kind: rkNone, why: ~"the selected ride has no GPS: it has no point of return"
    )
  let at = pointOfReturn(parts)
  if at.isNone:
    return Returned(
      kind: rkNone,
      why: ~"the selected ride stays near its start: it has no point of return",
    )
  Returned(kind: rkFound, at: at.get, ride: pickActivities(st)[0].label)

proc renameNear(
    g: Globals, st: Session, at: Position, radiusM: float, who: string
): int {.nimcall, raises: [].} =
  try:
    let ids = st.db.query(
      ActivityId,
      matchSql(
        st.userId,
        @[Resolved(kind: rtNear, lat: at.lat, lon: at.lon, km: radiusM / 1000.0)],
      ),
    )
    renameActivities(g, st, ids, who)
  except StoreError as e:
    failure(g, who, e.msg)

proc contribution*(): Contribution =
  ## The rides, offered to `nch landmarks`.
  contribute(
    landmarkRidesPoint,
    LandmarkRides(pointOfReturn: pointOfReturn, renameNear: renameNear),
  )
