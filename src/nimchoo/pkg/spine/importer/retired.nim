## Retiring activities: kept (so that their files are not imported again) but out of sight.  The view `activity`, which
## every other package reads, leaves them out; what spans rides (the efforts on the climbs, the record that the climbs
## were looked for, the selection) is forgotten by the triggers of the packages that keep it, and worked out again when
## one is shown again (`nch activities --unretire` runs the upkeep).

import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
import ../user/session

{.push raises: [].}

proc setRetired*(
    st: Session, ids: seq[ActivityId], retired: bool
): seq[ActivityId] {.raises: [StoreError].} =
  ## Retire the activities `ids` of the current user, or show them again; the ones that changed (those already so are
  ## left).
  result = st.db.query(
    ActivityId,
    "select a.id from activity_all a join file f on f.id = a.file_id where f.user_id = :userId " &
      "and a.retired = :was and a.id in (select value from json_each(:ids)) order by a.id",
    userId = st.userId,
    was = not retired,
    ids = jsonList(ids),
  )
  st.writing:
    st.db.execute(
      "update activity_all set retired = :retired where id in (select value from json_each(:ids))",
      retired = retired,
      ids = jsonList(result),
    )

proc countRetired*(st: Session): int {.raises: [StoreError].} =
  ## How many of the current user's activities are retired.
  st.db.scalar(
    int,
    "select count(*) from activity_all a join file f on f.id = a.file_id where f.user_id = :userId and a.retired",
    userId = st.userId,
  )
