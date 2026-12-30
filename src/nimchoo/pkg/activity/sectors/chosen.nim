## The selections of the sectors (`sector_selection`): a user's chosen sectors of each kind, which the kind's command
## lists and its subject's views show, as `activity_selection` is the activities'.  A kind's selection is its rows: the
## kind says which sectors are its (`members`, a piece of query of its own package, which may read its table), so that
## choosing climbs leaves the segments chosen, and the other way round.

import std/[options, sequtils, sets]
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/user/session
import ../../registry/subject/sort
import ./[kinds, sorting]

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

proc selectedIn*(st: Session, members: Sql): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind whose sectors `members` selects in the store's user's selection, in its order (for a
  ## kind's `describe`, which cannot name its kind).
  st.db.query(
    int64,
    sqlOf(
      "select sector_id from sector_selection where user_id = :userId and sector_id in ("
    )
      .with("userId", st.userId) & members & sqlOf(") order by n"),
  )

proc replaceSelection*(
    st: Session, k: SectorKind, ids: seq[int64]
) {.raises: [StoreError].} =
  ## Make the sectors `ids` of the kind the store's user's selection of that kind (`replaceChosen`).
  st.replaceChosen(k.members, ids)

proc chosenOf*(
    st: Session, k: SectorKind, order = none(Sorting)
): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind in the store's user's selection, in the order (none: the selection's own), retired ones
  ## too (a search with `--retired` may have chosen them).
  let orderBy =
    if order.isSome:
      orderSql(k, order.get)
    else:
      sqlOf("sel.n")
  st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(
        " join sector_selection sel on sel.sector_id = s.id where sel.user_id = :userId order by "
      )
      .with("userId", st.userId) & orderBy,
  )

proc ofActivities*(
    st: Store, k: SectorKind, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind (not retired) that the activities rode, in the kind's own order.
  if activities.len == 0:
    return
  st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(
        " where s.retired = 0 and exists (select 1 from effort e " &
          "where e.sector_id = s.id and e.activity_id in (select value from json_each(:ids))) order by " &
          k.natural.naturalSql
      )
      .with("ids", jsonList(activities)),
  )

proc chosenOfActivities*(
    st: Session, k: SectorKind, activities: seq[ActivityId]
): seq[int64] {.raises: [StoreError].} =
  ## The sectors of the kind in the store's user's selection that the activities rode, in the kind's own order: what a
  ## map of the activities draws of them, and compares attempts on.
  let chosen = chosenOf(st, k).toHashSet
  ofActivities(st, k, activities).filterIt(it in chosen)
