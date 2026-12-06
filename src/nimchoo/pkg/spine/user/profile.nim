## The user's profile (`user_profile`, which this package owns): the threshold heart rate and the heart-rate zones.

import std/options
import ../../resource/db/[statement, store]
import ../../../core/errors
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
  let got = db.queryOne(
    tuple[z1, z2, z3, z4, z5: Option[float]],
    """select zone1_pct, zone2_pct, zone3_pct, zone4_pct, zone5_pct from user_profile
      where user_id = :userId""",
    userId = userId,
  )
  if got.isSome and got.get.z1.isSome:
    let r = got.get
    [r.z1.get, r.z2.get, r.z3.get, r.z4.get, r.z5.get] # (all or none: the table's check)
  else:
    defaultZones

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

proc setZones*(st: Store, id: UserId, z: Zones) {.raises: [StoreError].} =
  st.db.execute(
    """insert into user_profile(user_id, zone1_pct, zone2_pct, zone3_pct, zone4_pct, zone5_pct)
        values (:userId, :z1, :z2, :z3, :z4, :z5)
      on conflict(user_id) do update set zone1_pct = excluded.zone1_pct, zone2_pct = excluded.zone2_pct,
        zone3_pct = excluded.zone3_pct, zone4_pct = excluded.zone4_pct, zone5_pct = excluded.zone5_pct""",
    userId = id,
    z1 = z[0],
    z2 = z[1],
    z3 = z[2],
    z4 = z[3],
    z5 = z[4],
  )

proc clearZones*(st: Store, id: UserId) {.raises: [StoreError].} =
  ## Back to the default zones.
  st.db.execute(
    """update user_profile set zone1_pct = null, zone2_pct = null, zone3_pct = null, zone4_pct = null,
        zone5_pct = null where user_id = :userId""",
    userId = id,
  )
