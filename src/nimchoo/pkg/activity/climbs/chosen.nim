## The climbs selection: the climbs a user has chosen (`climb_selection`), what `nch climbs` lists and the climbs subject's
## views show, as `activity_selection` is the activities'.  Chosen by `nch climbs CRITERIA --select` and by an import.

import std/options
import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
import ../../spine/user/session
import ../../registry/subject/sort
import ./sorting

{.push raises: [].}

proc replaceClimbSelection*(st: Session, ids: seq[int64]) {.raises: [StoreError].} =
  ## Make the climbs `ids` the climbs selection of the store's user, in place of the one there was, in their order: all
  ## or nothing.
  st.writing:
    st.db.execute(
      "delete from climb_selection where user_id = :userId", userId = st.userId
    )
    st.db.execute(
      """insert into climb_selection(user_id, segment_id, n)
          select :userId, value, min(key) from json_each(:ids) group by value""",
      userId = st.userId,
      ids = jsonList(ids),
    )

proc chosenClimbs*(
    st: Session, order = none(Sorting)
): seq[int64] {.raises: [StoreError].} =
  ## The climbs of the store's user's selection, in the order (none: the selection's own); a retired one is hidden, as it
  ## is from every list.
  let orderBy =
    if order.isSome:
      climbOrderSql(order.get)
    else:
      sqlOf("sel.n")
  st.db.query(
    int64,
    sqlOf(
      """select s.id from climb_selection sel join segment s on s.id = sel.segment_id
          join climb c on c.segment_id = s.id
          where sel.user_id = :userId and s.retired = 0 order by """
    )
      .with("userId", st.userId) & orderBy,
  )
