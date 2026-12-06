## The climbs selection: the climbs a user has chosen (`climb_selection`), what `nch climbs` lists and the climbs subject's
## views show, as `activity_selection` is the activities'.  Chosen by `nch climbs CRITERIA --select` and by an import.

import std/[json, options]
import ../../resource/db/[sqltext, statement]
import ../../resource/db/store
import ../../../core/[errors, line]
import ../../spine/user/session
import ../../registry/subject/sort
import ./sorting

{.push raises: [].}

proc writeOrder(st: Session, order: seq[string]) {.raises: [StoreError].} =
  st.db.execute(
    "delete from climb_selection_order where user_id = :userId", userId = st.userId
  )
  st.db.execute(
    """insert into climb_selection_order(user_id, n, key)
        select :userId, key, value from json_each(:order)""",
    userId = st.userId,
    order = $(%order),
  )

proc replaceClimbSelection*(
    st: Session, ids: seq[int64], order: seq[string] = @[]
) {.raises: [StoreError].} =
  ## Make the climbs `ids` the climbs selection of the store's user, in place of the one there was, in the order of the
  ## keys `order` (none: the default): all or nothing.
  st.writing:
    writeOrder(st, order)
    st.db.execute(
      "delete from climb_selection where user_id = :userId", userId = st.userId
    )
    st.db.execute(
      """insert or ignore into climb_selection(user_id, segment_id)
          select :userId, value from json_each(:ids)""",
      userId = st.userId,
      ids = jsonList(ids),
    )

proc reorderClimbSelection*(st: Session, order: seq[string]) {.raises: [StoreError].} =
  ## Keep the user's climbs selection in the order of the keys `order`.
  st.writing:
    writeOrder(st, order)

proc chosenClimbs*(
    st: Session, order: Sorting = defaultClimbOrder
): seq[int64] {.raises: [StoreError].} =
  ## The climbs of the store's user's selection, in the order; a retired one is hidden, as it is from every list.
  st.db.query(
    int64,
    sqlOf(
      """select s.id from climb_selection sel join segment s on s.id = sel.segment_id
          join climb c on c.segment_id = s.id
          where sel.user_id = :userId and s.retired = 0 order by """
    )
      .with("userId", st.userId) & climbOrderSql(order),
  )

proc keptClimbOrder*(st: Session): Sorting {.raises: [StoreError].} =
  ## The order of the user's climbs selection (the default if none is kept).
  let words = st.db.query(
    string,
    "select key from climb_selection_order where user_id = :userId order by n",
    userId = st.userId,
  )
  if words.len == 0:
    return defaultClimbOrder
  let order = sortingOf(climbKeys, words)
  if order.isNone:
    raiseStore(
      sortProblem(climbKeys, words).plainText & " (kept with the climbs selection)"
    )
  order.get
