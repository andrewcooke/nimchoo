## Retiring activities, and finding the ones to retire (the same ride twice: `overlapSql`).  A retired activity is kept
## (so that its file is not imported again) but out of sight: the view `activity`, which every other package reads, leaves
## it out; what spans rides (the efforts on the climbs, the record that the climbs were looked for, the selection) is
## forgotten by the triggers of the packages that keep it, and worked out again when it is shown again
## (`nch activities --unretire` runs the upkeep).

import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
import ../user/session

{.push raises: [].}

func overlapSql*(activity: string): string =
  ## The condition that the activity `activity` (an alias of `activity_all`) overlaps in time another of the same user's
  ## in the same state, retired or not: the same ride imported twice (a file changed, a file fixed, a friend's ride).
  "exists (select 1 from activity_all o join file fo on fo.id = o.file_id where o.start_epoch < " &
    activity & ".end_epoch and o.end_epoch > " & activity & ".start_epoch and o.id != " &
    activity & ".id and o.retired = " & activity &
    ".retired and fo.user_id = (select user_id from file where id = " & activity &
    ".file_id))"

proc overlapping*(st: Session, ids: seq[ActivityId]): int {.raises: [StoreError].} =
  ## How many of the activities `ids` overlap another of the user's in time (`overlapSql`).
  st.db.scalar(
    int,
    "select count(*) from activity_all a where a.id in (select value from json_each(:ids)) and " &
      overlapSql("a"),
    ids = jsonList(ids),
  )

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
