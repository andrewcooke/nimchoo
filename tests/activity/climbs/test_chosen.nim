import ../../support/climbrows
import std/[options, unittest]
import nimchoo/core/errors
import nimchoo/pkg/registry/subject/sort
import nimchoo/core/extension
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/[chosen, sorting, work]
import nimchoo/registry
import ../../support/climbdata

proc world(name: string): Session =
  ## A climb, ridden twice by the default user.
  let s = fresh(name)
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "default", "two", 2_000_000, 6.0, eastbound(6.0))
  discard ensureClimbs(s)
  s

suite "climbs selection":
  test "it is empty at first, and replaced as a whole":
    let s = world("chosen-replace")
    defer:
      s.close()
    check chosenClimbs(s).len == 0
    let all = s.db.query(int64, "select id from segment order by id")
    check all.len >= 1
    s.replaceClimbSelection(all)
    check chosenClimbs(s).len == all.len
    s.replaceClimbSelection(@[all[0]])
    check chosenClimbs(s) == @[all[0]]
    s.replaceClimbSelection(@[])
    check chosenClimbs(s).len == 0

  test "a retired climb is hidden from it, and comes back when unretired":
    let s = world("chosen-retired")
    defer:
      s.close()
    let all = s.db.query(int64, "select id from segment order by id")
    s.replaceClimbSelection(all)
    s.db.execute("update segment set retired = 1 where id = :id", id = all[0])
    check all[0] notin chosenClimbs(s)
    s.db.execute("update segment set retired = 0 where id = :id", id = all[0])
    check all[0] in chosenClimbs(s)

  test "deleting the climbs empties it":
    let s = world("chosen-delete")
    defer:
      s.close()
    s.replaceClimbSelection(s.db.query(int64, "select id from segment"))
    s.db.execute("delete from segment")
    check chosenClimbs(s).len == 0

  test "its order: the keys kept with it, the default if none; an import's has the default":
    let s = fresh("chosen-order")
    defer:
      s.close()
    for (length, gain, name) in [
      (1000.0, 50.0, "b"), (3000.0, 30.0, "a"), (2000.0, 90.0, "")
    ]:
      s.db.execute(
        "insert into segment(length_m, name) values (:l, :n)", l = length, n = name
      )
      s.db.climbOfLast(gain, 1.0)
    let all = s.db.query(int64, "select id from segment order by id")
    s.replaceClimbSelection(all, @["length"])
    check keptClimbOrder(s).words == @["length"]
    check chosenClimbs(s, keptClimbOrder(s)) == @[all[1], all[2], all[0]]
    check chosenClimbs(s) == @[all[2], all[0], all[1]] # (the biggest first)
    check chosenClimbs(s, sortingOf(climbKeys, @["name"]).get) ==
      @[all[1], all[0], all[2]] # (alphabetically, the unnamed last)
    s.reorderClimbSelection(@["efforts", "gradient"])
    check keptClimbOrder(s).words == @["efforts", "gradient"]
    s.replaceClimbSelection(all)
    check keptClimbOrder(s).words == @["gain"]
    s.reorderClimbSelection(@["speed"])
    expect StoreError:
      discard keptClimbOrder(s)

suite "climbs subject":
  test "the climbs are a subject, not the default, and count the selection":
    let found = extensions.get(subjectPoint)
    var climbs: seq[Subject]
    for x in found:
      if x.name == "climbs":
        climbs.add x
    check climbs.len == 1
    let s = world("chosen-subject")
    defer:
      s.close()
    check climbs[0].selected(s) == 0
    s.replaceClimbSelection(s.db.query(int64, "select id from segment"))
    check climbs[0].selected(s) > 0
