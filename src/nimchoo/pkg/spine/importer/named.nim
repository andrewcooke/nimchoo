## An activity's name and start place: columns of `activity`, which this package owns, so they are written here; `names`
## decides them (its contribution to `importer/after`, and `nch activities --rename`).  Null is "not named yet"; '' is
## "looked, and nothing to call it".

import ../../../core/[errors, ids]
import ../../resource/db/[statement, store]

{.push raises: [].}

proc pending*(st: Store): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities not named yet, in the order they began.
  st.db.query(
    ActivityId, "select id from activity where name is null order by start_epoch, id"
  )

proc writeName*(
    st: Store, id: ActivityId, startPlace, name: string
) {.raises: [StoreError].} =
  ## The activity's start place and name ('' for none found).
  st.db.execute(
    "update activity set start_place = :startPlace, name = :name where id = :id",
    startPlace = startPlace,
    name = name,
    id = id,
  )

proc forgetNames*(st: Store, ids: seq[ActivityId]) {.raises: [StoreError].} =
  ## Forget the start place and the name of these activities (null), so that they are named again: after a landmark is
  ## added, or the rules change (`nch activities --rename`).
  st.db.execute(
    "update activity set start_place = null, name = null where id in (select value from json_each(:ids))",
    ids = jsonList(ids),
  )
