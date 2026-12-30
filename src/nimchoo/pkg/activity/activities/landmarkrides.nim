## What `nch landmarks` needs of the activities (`names/rides`): the point of return of the selected ride.

import std/options
import ../../../core/[errors, extension, markup]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../reference/names/[activity, naming, rides]
import ../../registry/subject/subjects
import ./subject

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

proc contribution*(): Contribution =
  ## The rides, offered to `nch landmarks`.
  contribute(landmarkRidesPoint, LandmarkRides(pointOfReturn: pointOfReturn))
