## The selection: the activities that commands work on unless they are told otherwise, kept in the database for the
## user.

import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ../user/session

{.push raises: [].}

func selectedSql*(user: UserId): Sql =
  ## The user's selection, as a piece of a query: "(select activity_id from activity_selection where user_id =
  ## :selectionUser)", to follow `a.id in` (the one way any package reads the table; a piece may be used more than once
  ## in a query).
  sqlOf("(select activity_id from activity_selection where user_id = :selectionUser)")
    .with("selectionUser", user)

proc selectedCount*(st: Session): int {.raises: [StoreError].} =
  ## How many activities the user's selection holds.
  st.db.scalar(int, sqlOf("select count(*) from ") & selectedSql(st.userId))

proc replaceSelection*(st: Session, ids: seq[ActivityId]) {.raises: [StoreError].} =
  ## Make the activities `ids` the selection of the store's user, in place of the one there was, in their order: all or
  ## nothing.  (The caller says which, and in what order: a query that joins other packages' tables is its own to run.)
  st.writing:
    st.db.execute(
      "delete from activity_selection where user_id = :userId", userId = st.userId
    )
    st.db.execute(
      """insert into activity_selection(user_id, activity_id, n)
          select :userId, value, key from json_each(:ids)""",
      userId = st.userId,
      ids = jsonList(ids),
    )

func selectionPlaceSql*(user: UserId): Sql =
  ## The place in the user's selection of the activity `a`, as a piece of a query to follow `order by` (null if it is
  ## not selected).
  sqlOf(
    "(select n from activity_selection where user_id = :placeUser and activity_id = a.id)"
  )
    .with("placeUser", user)

proc selectedIds*(st: Session): seq[ActivityId] {.raises: [StoreError].} =
  ## The ids of the current selection of the store's user, in the selection's order.
  st.db.query(
    ActivityId,
    "select activity_id from activity_selection where user_id = :userId order by n",
    userId = st.userId,
  )
