## `nch activities --retire`, `--unretire` and `--retired`: retired activities are kept but out of sight.

import std/[options, os, sequtils, strutils, times, unittest]
import nimchoo/core/[extension, globals, ids, line, tabular]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/importer/[remove, retired]
import nimchoo/pkg/spine/selection/selection
import nimchoo/pkg/spine/user/session
from nimchoo/pkg/registry/subject/values import valuePoint
import nimchoo/pkg/activity/activities/[criteria, sorting]
import nimchoo/pkg/activity/activities/command as activitiesCommand
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[rooms, testglobals, userdata]

let dir = getTempDir() / "nch-test-retire"
let listed = activityValues(extensions.get(valuePoint)) ## (as the command has them)

func printed(l: Listing): seq[Line] =
  ## The listing as it is printed.
  l.notes & l.table.linesOf & (if l.last.isSome: @[l.last.get] else: @[])

proc fresh(name: string): string =
  removeDir(dir / name)
  createDir(dir / name)
  dir / name / "x.db"

proc open(d: string): Session =
  openSession(d, allFragments, access = allAccess, extensions = extensions)

proc run(d: string, args: varargs[string]): int =
  activitiesCommand.run(testGlobals(d), @args)

proc idOf(s: Session, name: string): ActivityId =
  s.db.scalar(
    ActivityId,
    "select a.id from activity_all a join file f on f.id = a.file_id where f.name = :name",
    name = name,
  )

proc ride(s: Session, name: string, start, stop: int, retired = false) =
  ## An activity of its own file, from `start` to `stop`.
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
    userId = s.userId,
    name = name,
  )
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch, retired) select id, 0, :start, :stop, :start, :stop, :retired from file where name = :name",
    name = name,
    start = start,
    stop = stop,
    retired = retired,
  )

proc found(s: Session, filters: seq[Resolved], retired = false): seq[ActivityId] =
  s.db.query(
    ActivityId, matchSql(s.userId, filters, retired = retired) & " order by a.id"
  )

suite "activities: duplicates":
  test "the activities that overlap another of the user's in time, in the same state, retired or not":
    let s = open(fresh("dups"))
    defer:
      s.close()
    s.ride("a", 0, 100)
    s.ride("b", 50, 150) # (overlaps a)
    s.ride("c", 150, 200) # (touches b: no overlap)
    s.ride("d", 300, 400)
    s.ride("e", 350, 360, retired = true) # (overlaps d, but retired)
    s.ride("f", 355, 390, retired = true) # (overlaps e)
    let dups = @[Resolved(kind: rtDuplicates)]
    check s.found(dups) == @[s.idOf("a"), s.idOf("b")]
    check s.found(dups, retired = true) == @[s.idOf("e"), s.idOf("f")]
    check overlapping(s, @[s.idOf("a"), s.idOf("c"), s.idOf("d")]) == 1

  test "marked as distinct, two that overlap are not duplicates; only pairs among those given that overlap are marked":
    let s = open(fresh("distinct"))
    defer:
      s.close()
    s.ride("a", 0, 100)
    s.ride("b", 50, 150)
    s.ride("c", 60, 70)
    s.ride("d", 300, 400)
    let dups = @[Resolved(kind: rtDuplicates)]
    check markDistinct(s, @[s.idOf("a"), s.idOf("b"), s.idOf("d")]) == 1
      # (a-b; d overlaps nothing)
    check s.found(dups) ==
      @[s.idOf("a"), s.idOf("b"), s.idOf("c")] # (each still overlaps c)
    check markDistinct(s, @[s.idOf("a"), s.idOf("b"), s.idOf("c")]) == 2
      # (a-c, b-c: a-b is marked)
    check s.found(dups).len == 0
    check markDistinct(s, @[s.idOf("a"), s.idOf("b"), s.idOf("c")]) == 0

  test "another user's activity at the same time is not a duplicate":
    let d = fresh("dupsusers")
    let s = open(d)
    addUser(d, "bob")
    defer:
      s.close()
    s.ride("a", 0, 100)
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) select id, 'bob', 'bob', 0 from user where name = 'bob'"
    )
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select id, 0, 0, 100, 0, 100 from file where name = 'bob'"
    )
    check s.found(@[Resolved(kind: rtDuplicates)]).len == 0

  test "listed by their start, each group of rides that overlap is shaded as one; with --sort, every other row":
    let s = open(fresh("dupsshaded"))
    defer:
      s.close()
    s.ride("a", 0, 100)
    s.ride("b", 50, 150)
    s.ride("c", 60, 70) # (a, b and c: one group)
    s.ride("d", 300, 400)
    s.ride("e", 350, 360) # (d and e: another)
    proc shaded(args: varargs[string]): seq[bool] =
      let p = parseArgs(@args, utc(), values = listed)
      doAssert p.problem == "", p.problem
      for l in listActivities(s, p.params, utc(), dwColour).printed:
        result.add l.anyIt(styleName"alt" in it.styles)

    let rows = shaded("--duplicates")
    # (the headings, e d, c b a, the last line)
    check rows[1 .. 5] == @[true, true, false, false, false]
    let sorted = shaded("--duplicates", "--sort", "start")
    check sorted[1 .. 5] == @[true, false, true, false, true]

suite "activities: retiring":
  test "retired, an activity leaves the searches and the selection; --retired finds it; --unretire shows it again":
    let d = fresh("cycle")
    block:
      let s = open(d)
      fill(s, "a")
      fill(s, "b")
      s.close()
    check run(d, "--paths", "a", "--retire") == exitOk
    block:
      let s = open(d)
      check s.count("activity") == 1 and s.count("activity_all") == 2
      check selectedIds(s) == @[s.idOf("b")]
      check countRetired(s) == 1
      s.close()
    check run(d, "--paths", "a", "--retire") == exitOk # (nothing to do: none found)
    check run(d, "--retired", "--select") == exitUsage
    check run(d, "--retired", "--unretire") == exitOk
    let s = open(d)
    defer:
      s.close()
    check s.count("activity") == 2 and countRetired(s) == 0
    check selectedIds(s) == @[s.idOf("b")] # (shown again, not chosen again)

  test "only the user's own, and only those that change":
    let d = fresh("own")
    let s = open(d)
    defer:
      s.close()
    fill(s, "a")
    let a = s.idOf("a")
    check setRetired(s, @[a], true) == @[a]
    check setRetired(s, @[a], true).len == 0
    check setRetired(s, @[a], false) == @[a]

  test "a retired activity may be deleted; its file stays while another, retired, holds it":
    let d = fresh("delete")
    let s = open(d)
    defer:
      s.close()
    fill(s, "a")
    let first = s.idOf("a")
    s.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch, retired) select file_id, 1, 20, 30, 20, 30, 1 from activity_all"
    )
    discard deleteActivities(s, planDelete(s, @[first]))
    check s.count("activity_all") == 1 and s.count("file") == 1
      # (the retired session keeps the file: importing it again finds it known)
    let retired = s.db.scalar(ActivityId, "select id from activity_all")
    check planDelete(s, @[retired]).ids == @[retired]
