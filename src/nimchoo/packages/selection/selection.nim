## The selection: the activities that commands work on unless they are told otherwise, kept in the database for the user.

import ../db/[sqltext, statement, store]
import ../../core/[errors, ids]
import ../user/session

{.push raises: [].}

func selectedSql*(user: UserId): Sql =
  ## The user's selection, as a piece of a query: "(select activity_id from activity_selection where user_id =
  ## :selectionUser)", to follow `a.id in ` (the one way any package reads the table; a piece may be used more than once in
  ## a query).
  sqlOf("(select activity_id from activity_selection where user_id = :selectionUser)")
    .with("selectionUser", user)

proc selectedCount*(st: Session): int {.raises: [StoreError].} =
  ## How many activities the user's selection holds.
  st.db.scalar(int, sqlOf("select count(*) from ") & selectedSql(st.userId))

proc replaceSelection*(st: Session, ids: seq[ActivityId]) {.raises: [StoreError].} =
  ## Make the activities `ids` the selection of the store's user, in place of the one there was: all or nothing.
  ## (The caller says which: a query that joins other packages' tables is its own to run.)
  st.writing:
    st.db.execute(
      "delete from activity_selection where user_id = :userId", userId = st.userId
    )
    st.db.execute(
      """insert into activity_selection(user_id, activity_id)
          select :userId, value from json_each(:ids)""",
      userId = st.userId,
      ids = jsonList(ids),
    )

proc selectedIds*(st: Session): seq[ActivityId] {.raises: [StoreError].} =
  ## The ids of the current selection of the store's user, in order.
  st.db.query(
    ActivityId, sqlOf("select * from ") & selectedSql(st.userId) & " order by 1"
  )
