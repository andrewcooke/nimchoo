import std/[options, unittest]
import nimchoo/core/extension
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, subjects, values]
import nimchoo/pkg/activity/climbs/[climbvalues, sectorkind]
import nimchoo/pkg/activity/sectors/[chosen, sorting]
import nimchoo/registry
import ../../support/[climbdata, climbrows]

proc world(name: string): Session =
  ## A climb, ridden twice by the default user.
  let s = fresh(name)
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "default", "two", 2_000_000, 6.0, eastbound(6.0))
  discard workOut(s)
  s

suite "climbs selection":
  test "it is empty at first, and replaced as a whole":
    let s = world("chosen-replace")
    defer:
      s.close()
    check chosenOf(s, climbKind).len == 0
    let all = s.db.query(int64, "select id from sector order by id")
    check all.len >= 1
    s.replaceSelection(climbKind, all)
    check chosenOf(s, climbKind).len == all.len
    s.replaceSelection(climbKind, @[all[0]])
    check chosenOf(s, climbKind) == @[all[0]]
    s.replaceSelection(climbKind, @[])
    check chosenOf(s, climbKind).len == 0

  test "retiring a climb takes it out of every selection; showing it again does not put it back":
    let s = world("chosen-retired")
    defer:
      s.close()
    let all = s.db.query(int64, "select id from sector order by id")
    s.replaceSelection(climbKind, all)
    s.db.execute("update sector set retired = 1 where id = :id", id = all[0])
    check all[0] notin chosenOf(s, climbKind)
    s.db.execute("update sector set retired = 0 where id = :id", id = all[0])
    check all[0] notin chosenOf(s, climbKind)

  test "deleting the climbs empties it":
    let s = world("chosen-delete")
    defer:
      s.close()
    s.replaceSelection(climbKind, s.db.query(int64, "select id from sector"))
    s.db.execute("delete from sector")
    check chosenOf(s, climbKind).len == 0

  test "its order: as it was chosen; another given, it lists in that one; an import's is the biggest first":
    let s = fresh("chosen-order")
    defer:
      s.close()
    for (length, gain, name) in [
      (1000.0, 50.0, "b"), (3000.0, 30.0, "a"), (2000.0, 90.0, "")
    ]:
      s.db.execute(
        "insert into sector(length_m, name) values (:l, :n)",
        l = length,
        n = (if name.len == 0: none(string) else: some(name)),
      )
      s.db.climbOfLast(gain, 1.0)
    let all = s.db.query(int64, "select id from sector order by id")
    s.replaceSelection(climbKind, @[all[1], all[2], all[0]])
    check chosenOf(s, climbKind) == @[all[1], all[2], all[0]] # (as given)
    check chosenOf(s, climbKind, some(defaultClimbOrder)) ==
      @[all[2], all[0], all[1]] # (the biggest first)
    check chosenOf(
      s,
      climbKind,
      sortingOf(keysOf(valuesOf(s.extensions.get(valuePoint), "climbs")), @["name"]),
    ) == @[all[1], all[0], all[2]] # (alphabetically, the one not yet named last)
    s.replaceSelection(climbKind, @[all[0], all[0], all[2]])
    check chosenOf(s, climbKind) ==
      @[all[0], all[2]] # (given twice: once, at its first place)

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
    check climbs[0].selected(s).len == 0
    s.replaceSelection(climbKind, s.db.query(int64, "select id from sector"))
    check climbs[0].selected(s).len > 0
