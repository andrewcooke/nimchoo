## The user's profile (`user_profile` and `user_zone`, which this package owns): the threshold heart rate and the
## heart-rate zones.

import std/options
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./zones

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

proc zonesOf*(db: DbConn, userId: UserId): Zones {.raises: [StoreError].} =
  ## The user's zones (the default if they have given none): the one reader of them.
  let edges = db.query(
    float,
    "select upper_pct from user_zone where user_id = :userId order by n",
    userId = userId,
  )
  if edges.len == 0:
    return defaultZones
  let z = zonesOf(edges)
  doAssert z.isSome,
    "the zones stored are those `setZones` was given, which were checked"
  z.get

proc heartOf*(db: DbConn, userId: UserId): Option[Heart] {.raises: [StoreError].} =
  ## The user's threshold heart rate and zones; none if they have no threshold heart rate.
  let fthr = fthrOf(db, userId)
  if fthr.isSome:
    some(Heart(fthr: fthr.get, zones: zonesOf(db, userId)))
  else:
    none(Heart)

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

proc clearZones*(st: Store, id: UserId) {.raises: [StoreError].} =
  ## Back to the default zones.
  st.db.execute("delete from user_zone where user_id = :userId", userId = id)

proc setZones*(st: Store, id: UserId, z: Zones) {.raises: [StoreError].} =
  ## The user's zones in place of those they had (inside the caller's write transaction); nothing written if they are
  ## the same (writing them deletes the user's impulses: `models`'s triggers).
  if zonesOf(st.db, id) == z:
    return
  clearZones(st, id)
  if z == defaultZones: # (kept as none: then rows mean zones of their own)
    return
  for k, pct in z.edges:
    st.db.execute(
      "insert into user_zone(user_id, n, upper_pct) values (:userId, :n, :pct)",
      userId = id,
      n = k + 1,
      pct = pct,
    )
