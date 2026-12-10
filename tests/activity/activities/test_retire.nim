## `nch activities --retire`, `--unretire` and `--retired`: retired activities are kept but out of sight.

import std/[os, unittest]
import nimchoo/core/[globals, ids]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/[remove, retired]
import nimchoo/pkg/spine/selection/selection
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/activities/command as activitiesCommand
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[testglobals, userdata]

let dir = getTempDir() / "nch-test-retire"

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
