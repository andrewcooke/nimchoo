## The climbs selection: the climbs a user has chosen (their rows of `sectors/chosen`), what `nch climbs` lists and the
## climbs subject's views show, as `activity_selection` is the activities'.  Chosen by `nch climbs CRITERIA --select` and
## by an import.

import std/options
import ../../../core/errors
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../registry/subject/sort
import ../sectors/chosen as sectorsChosen
import ./sorting

{.push raises: [].}

proc replaceClimbSelection*(st: Session, ids: seq[int64]) {.raises: [StoreError].} =
  ## Make the climbs `ids` the climbs selection of the store's user, in place of the one there was, in their order: all
  ## or nothing.
  st.replaceChosen(sqlOf("select sector_id from climb"), ids)

proc chosenClimbs*(
    st: Session, order = none(Sorting)
): seq[int64] {.raises: [StoreError].} =
  ## The climbs of the store's user's selection, in the order (none: the selection's own), retired ones too (a search
  ## with `--retired` may have chosen them).
  let orderBy =
    if order.isSome:
      climbOrderSql(order.get)
    else:
      sqlOf("sel.n")
  st.db.query(
    int64,
    sqlOf(
      """select s.id from sector_selection sel join sector s on s.id = sel.sector_id
          join climb c on c.sector_id = s.id
          where sel.user_id = :userId order by """
    )
      .with("userId", st.userId) & orderBy,
  )
