## The user's profile (`user_profile`, which this package owns): the threshold heart rate.

import std/options
import ../db/[statement, store]
import ../../core/errors

{.push raises: [].}

proc fthrOf*(db: DbConn, userId: UserId): Option[int] {.raises: [StoreError].} =
  ## The user's threshold heart rate, if they have one: the one reader of it.
  let got = db.queryOne(
    Option[int],
    "select fthr_bpm from user_profile where user_id = :userId",
    userId = userId,
  )
  if got.isSome:
    got.get
  else:
    none(int)

proc setFthr*(st: Store, id: UserId, fthr: int) {.raises: [StoreError].} =
  st.db.execute(
    """insert into user_profile(user_id, fthr_bpm) values (:userId, :fthr)
      on conflict(user_id) do update set fthr_bpm = excluded.fthr_bpm""",
    userId = id,
    fthr = fthr,
  )

proc clearFthr*(st: Store, id: UserId) {.raises: [StoreError].} =
  st.db.execute(
    "update user_profile set fthr_bpm = null where user_id = :userId", userId = id
  )
