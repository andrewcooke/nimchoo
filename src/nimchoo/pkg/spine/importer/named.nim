## An activity's name and start place, and its time zone: columns of `activity`, which this package owns, so they are
## written here; `names` decides them (its task `ride-names` of `upkeep/tasks`).  Null is "not named yet"; '' is
## "looked, and nothing to call it".

import std/options
import ../../../core/[errors, ids]
import ../../library/time/time
import ../../resource/db/[statement, store]

{.push raises: [].}

proc pending*(st: Store): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities not named yet, in the order they began.
  st.db.query(
    ActivityId, "select id from activity where name is null order by start_epoch, id"
  )

proc writeName*(
    st: Store,
    id: ActivityId,
    startPlace, name: string,
    zone: Option[string],
    zoneOffsetS: Option[int],
) {.raises: [StoreError].} =
  ## The activity's start place and name ('' for none found), its time zone (none: none found), and the offset of the
  ## zone's clock when it started (none: not known).
  st.db.execute(
    "update activity_all set start_place = :startPlace, name = :name, zone = :zone, zone_offset_s = :offset where id = :id",
    startPlace = startPlace,
    name = name,
    zone = zone,
    offset = zoneOffsetS,
    id = id,
  )

proc startAndFileOffset*(
    st: Store, id: ActivityId
): tuple[start: UnixTime, fileOffsetS: Option[int]] {.raises: [StoreError].} =
  ## When the activity started, and the zone its file gives (none: it gives none).
  let r = st.db.scalar(
    tuple[start: int64, fileOffsetS: Option[int]],
    "select start_epoch, file_offset_s from activity where id = :id",
    id = id,
  )
  (start: UnixTime(r.start), fileOffsetS: r.fileOffsetS)

proc forgetNames*(st: Store, ids: seq[ActivityId]) {.raises: [StoreError].} =
  ## Forget the start place and the name of these activities (null), so that they are named again: after a landmark is
  ## made or deleted.
  st.db.execute(
    "update activity_all set start_place = null, name = null where id in (select value from json_each(:ids))",
    ids = jsonList(ids),
  )
