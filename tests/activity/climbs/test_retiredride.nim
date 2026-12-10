## A retired ride (`nch activities --retire`) has no efforts and was not looked at for climbs; shown again, the climbs'
## work finds its efforts again.

import std/unittest
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/work
import ../../support/[climbdata, userdata]

proc efforts(s: Session, tag: string): int =
  s.db.scalar(
    int,
    "select count(*) from effort e join activity_all a on a.id = e.activity_id join file f on f.id = a.file_id where f.name = :tag",
    tag = tag,
  )

proc looked(s: Session, tag: string): int =
  s.db.scalar(
    int,
    "select count(*) from climbs_done c join activity_all a on a.id = c.activity_id join file f on f.id = a.file_id where f.name = :tag",
    tag = tag,
  )

proc retire(s: Session, tag: string, retired: bool) =
  s.db.execute(
    "update activity_all set retired = :retired where file_id = (select id from file where name = :tag)",
    retired = retired,
    tag = tag,
  )

suite "climbs: a retired ride":
  test "retired, its efforts and its record of being looked at go; shown again, the work finds them again":
    let s = fresh("retiredride")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    discard ensureClimbs(s)
    let before = s.efforts("two")
    check before > 0 and s.looked("two") == 1
    s.retire("two", true)
    check s.efforts("two") == 0 and s.looked("two") == 0
    check s.efforts("one") > 0 # (the other ride keeps its own)
    discard ensureClimbs(s)
    check s.efforts("two") == 0 # (retired: not looked at)
    s.retire("two", false)
    discard ensureClimbs(s)
    check s.efforts("two") == before and s.looked("two") == 1
