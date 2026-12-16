## The selections of the sectors (sectors/chosen): one table, a selection for each kind, each replaced alone.

import std/unittest
import nimchoo/core/ids
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/sectorkind
import nimchoo/pkg/activity/sectors/chosen
import ../../support/[climbdata, climbrows]

let
  climbs = sqlFrom("select sector_id from climb", "climbs") # (as the kind writes it)
  segments = sqlFrom("select sector_id from segment", "segments")

proc world(name: string): Session =
  ## Two climbs (1, 2) and two segments (3, 4).
  result = fresh(name)
  for k in 1 .. 4:
    result.db.execute("insert into sector(length_m) values (1000)")
    if k <= 2:
      result.db.climbOfLast(50.0, 5.0)
    else:
      result.db.execute(
        "insert into segment(sector_id, path) values (last_insert_rowid(), 'path ' || last_insert_rowid())"
      )

proc chosen(s: Session): seq[int64] =
  ## Every kind's, climbs first, each in its order.
  s.db.query(
    int64,
    """select sel.sector_id from sector_selection sel
        where sel.user_id = :userId
        order by sel.sector_id in (select sector_id from segment), sel.n""",
    userId = s.userId,
  )

suite "sectors: the selections":
  test "choosing one kind leaves the other chosen, each in its own order":
    let s = world("chosen-kinds")
    defer:
      s.close()
    s.replaceChosen(climbs, @[2'i64, 1])
    s.replaceChosen(segments, @[4'i64])
    check s.chosen == @[2'i64, 1, 4]
    s.replaceChosen(segments, @[4'i64, 3])
    check s.chosen == @[2'i64, 1, 4, 3] # (the climbs kept)
    s.replaceChosen(climbs, @[])
    check s.chosen == @[4'i64, 3] # (the segments kept)

  test "retiring a sector takes it out of every selection":
    let s = world("chosen-retired")
    defer:
      s.close()
    s.replaceChosen(climbs, @[1'i64, 2])
    s.replaceChosen(segments, @[3'i64])
    s.db.execute("update sector set retired = 1 where id in (1, 3)")
    check s.chosen == @[2'i64]

  test "a sector of another kind given as one of the kind is a bug":
    let s = world("chosen-wrong")
    defer:
      s.close()
    expect AssertionDefect:
      s.replaceChosen(climbs, @[3'i64])

suite "sectors: those of given activities":
  test "the climbs of the activities named, not of the selection":
    let s = fresh("of-activities")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    defer:
      s.close()
    let all = s.db.query(ActivityId, "select id from activity")
    check ofActivities(s, climbKind, all).len == 1
    check ofActivities(s, climbKind, @[]).len == 0
    check ofActivities(s, climbKind, @[ActivityId(99999)]).len == 0
    s.db.execute("update sector set retired = 1")
    check ofActivities(s, climbKind, all).len == 0 # (a retired climb is hidden)
