## The selections of the sectors (`sector_selection`): a user's chosen sectors of each kind, which the kind's command
## lists and its subject's views show, as `activity_selection` is the activities'.  A kind's selection is its rows: the
## kind says which sectors are its (`members`, a piece of query of its own package, which may read its table), so that
## choosing climbs leaves the segments chosen, and the other way round.

import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
import ../../spine/user/session

{.push raises: [].}

proc replaceChosen*(
    st: Session, members: Sql, ids: seq[int64]
) {.raises: [StoreError].} =
  ## Make the sectors `ids` (all of the kind whose sectors `members` selects: "select sector_id from climb") the
  ## store's user's selection of that kind, in place of the one there was, in their order: all or nothing.
  doAssert st.db.scalar(
    int,
    sqlOf("select count(*) from json_each(:ids) where value not in (").with(
      "ids", jsonList(ids)
    ) & members & sqlOf(")"),
  ) == 0, "the sectors chosen are of the kind whose selection is replaced"
  st.writing:
    st.db.execute(
      sqlOf("delete from sector_selection where user_id = :userId and sector_id in (")
        .with("userId", st.userId) & members & sqlOf(")")
    )
    st.db.execute(
      sqlOf(
        """insert into sector_selection(user_id, sector_id, n)
          select :userId, value, min(key) from json_each(:ids) group by value"""
      )
        .with("userId", st.userId)
        .with("ids", jsonList(ids))
    )
