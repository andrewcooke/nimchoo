## Sectors of a kind found by name (src/nimchoo/pkg/activity/sectors/byname.nim), on climbs.

import std/[strutils, unittest]
import nimchoo/core/errors
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/[found, params, sectorkind]
import nimchoo/pkg/activity/sectors/byname
import ../../support/[climbdata, userdata]

proc ridden(s: Session): seq[int64] =
  ## The climbs the selected activities went up (`--ridden`).
  foundClimbs(s, ClimbCriteria(ridden: true)).ids

proc world(name: string): Session =
  ## The default user rode at 5 and at 6 m/s, bob at 4 m/s; only the slowest-but-one ride is selected.
  let s = fresh(name)
  addUser(s.path, "bob")
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "bob", "two", 2_000_000, 4.0, eastbound(4.0))
  addRide(s, "default", "three", 3_000_000, 6.0, eastbound(6.0))
  discard workOut(s)
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity where start_epoch = 1000000",
    userId = s.userId,
  )
  s

suite "sectors by name":
  test "--names: the climbs whose shown name holds the text, case and accents ignored":
    let s = world("attempts-name")
    defer:
      s.close()
    s.db.execute("update sector set name = 'Cuesta Chacabuco', manual = 1")
    check named(s, climbKind, @["chacabuco"]).len == 1
    check named(s, climbKind, @["CUESTA"]).len == 1
    try:
      discard named(s, climbKind, @["nothing", "cuesta"])
      check false
    except StoreError as e:
      check "'nothing'" in e.msg # (refused, as `activities --climbs` refuses it)
    s.db.execute("delete from activity_selection") # (the selection is not looked at)
    check named(s, climbKind, @["cuesta"]).len == 1
  test "--names: a number is text, found in a name, never a climb's id":
    let s = world("attempts-number")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select id from sector")
    expect StoreError:
      discard named(s, climbKind, @[$id])
    s.db.execute("update sector set name = 'Ruta " & $id & "', manual = 1")
    check named(s, climbKind, @[$id]) == @[id] # (found by name now)

  test "each text gets its climbs (none: no climb has it); retired ones only when asked":
    let s = world("attempts-rule")
    defer:
      s.close()
    s.db.execute("update sector set name = 'Cuesta Chacabuco', manual = 1")
    let id = s.db.scalar(int64, "select id from sector")
    check sectorsNamed(s, climbKind, @["chacabuco", "nothing"], retiredToo = false) ==
      @[("chacabuco", @[id]), ("nothing", newSeq[int64]())]
    s.db.execute("update sector set retired = 1")
    check sectorsNamed(s, climbKind, @["cuesta"], retiredToo = false)[0].ids.len == 0
    check sectorsNamed(s, climbKind, @["cuesta"], retiredToo = true)[0].ids == @[id]
    check sectorsNamed(s, climbKind, @["farellones 2"], retiredToo = true)[0].ids.len ==
      0
