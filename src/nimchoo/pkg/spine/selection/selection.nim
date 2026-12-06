## The selection: the activities that commands work on unless they are told otherwise, kept in the database for the user.

import std/json
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ../user/session

{.push raises: [].}

func selectedSql*(user: UserId): Sql =
  ## The user's selection, as a piece of a query: "(select activity_id from activity_selection where user_id =
  ## :selectionUser)", to follow `a.id in` (the one way any package reads the table; a piece may be used more than once in
  ## a query).
  sqlOf("(select activity_id from activity_selection where user_id = :selectionUser)")
    .with("selectionUser", user)

proc selectedCount*(st: Session): int {.raises: [StoreError].} =
  ## How many activities the user's selection holds.
  st.db.scalar(int, sqlOf("select count(*) from ") & selectedSql(st.userId))

proc writeOrder(st: Session, order: seq[string]) {.raises: [StoreError].} =
  st.db.execute(
    "delete from activity_selection_order where user_id = :userId", userId = st.userId
  )
  st.db.execute(
    """insert into activity_selection_order(user_id, n, key)
        select :userId, key, value from json_each(:order)""",
    userId = st.userId,
    order = $(%order),
  )

proc replaceSelection*(
    st: Session, ids: seq[ActivityId], order: seq[string] = @[]
) {.raises: [StoreError].} =
  ## Make the activities `ids` the selection of the store's user, in place of the one there was, in the order of the keys
  ## `order` (none: the default): all or nothing.  (The caller says which: a query that joins other packages' tables is
  ## its own to run.)
  st.writing:
    writeOrder(st, order)
    st.db.execute(
      "delete from activity_selection where user_id = :userId", userId = st.userId
    )
    st.db.execute(
      """insert into activity_selection(user_id, activity_id)
          select :userId, value from json_each(:ids)""",
      userId = st.userId,
      ids = jsonList(ids),
    )

proc reorderSelection*(st: Session, order: seq[string]) {.raises: [StoreError].} =
  ## Keep the user's selection in the order of the keys `order`.
  st.writing:
    writeOrder(st, order)

proc selectedIds*(st: Session): seq[ActivityId] {.raises: [StoreError].} =
  ## The ids of the current selection of the store's user, in order.
  st.db.query(
    ActivityId, sqlOf("select * from ") & selectedSql(st.userId) & " order by 1"
  )

proc keptOrder*(st: Session): seq[string] {.raises: [StoreError].} =
  ## The keys of the order of the user's selection, the first counting most (none: the default).
  st.db.query(
    string,
    "select key from activity_selection_order where user_id = :userId order by n",
    userId = st.userId,
  )
