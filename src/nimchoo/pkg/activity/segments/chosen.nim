## The segments selection: the segments a user has chosen (their rows of `sectors/chosen`), what the segments subject's
## views show, as the climbs selection is the climbs'.  Chosen by an import: the segments of the new activities.

import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../sectors/chosen as sectorsChosen

{.push raises: [].}

proc replaceSegmentSelection*(st: Session, ids: seq[int64]) {.raises: [StoreError].} =
  ## Make the segments `ids` the segments selection of the store's user, in place of the one there was, in their order
  ## (the climbs selection is kept).
  st.replaceChosen(sqlOf("select sector_id from segment"), ids)

proc chosenSegments*(st: Session): seq[int64] {.raises: [StoreError].} =
  ## The segments of the store's user's selection, in its order.
  st.db.query(
    int64,
    """select sel.sector_id from sector_selection sel join segment g on g.sector_id = sel.sector_id
        where sel.user_id = :userId order by sel.n""",
    userId = st.userId,
  )

proc segmentsOfActivities*(
    st: Session, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The segments (not retired) that the activities rode, the longest first.
  if activities.len == 0:
    return
  st.db.query(
    int64,
    """select s.id from sector s join segment g on g.sector_id = s.id where s.retired = 0 and exists
        (select 1 from effort e where e.sector_id = s.id and e.activity_id in (select value from json_each(:ids)))
        order by s.length_m desc, s.id""",
    ids = jsonList(activities),
  )
