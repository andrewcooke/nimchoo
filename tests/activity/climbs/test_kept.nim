## The climbs and their names kept up to date (climbs/kept.nim): the tasks `climbs` and `climb-names`.

import std/[options, os, sequtils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/library/ui/vocabulary
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/[step, upkeep]
import nimchoo/pkg/activity/climbs/kept
import nimchoo/pkg/activity/sectors/efforts
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, env, shims]

let dir = getTempDir() / "nch-test-climbs-kept"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc addActivity(s: Session, sha: string): int64 =
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
    userId = s.userId,
    name = sha,
    sha256 = sha,
  )
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select max(id), 0, 0, 1, 0, 1 from file"
  )
  s.db.scalar(int64, "select max(id) from activity")

let ctx = quietContext(Globals(offline: true))

useTestCache() # (the places are looked for in the test cache, never the real one)

suite "climbs: kept up to date":
  test "the point has the tasks, names after climbs after terrain and efforts":
    let names = extensions.get(upkeepPoint).mapIt(it.name)
    check names.find("terrain") in 0 ..< names.find("climbs")
    check names.find("efforts") in 0 ..< names.find("climbs")
    check names.find("climbs") in 0 ..< names.find("climb-names")
    check climbNamesTask.needs == @["climbs"] and
      climbsTask.needs == @["terrain", "efforts"]
    check "climb" in climbsTask.keeps and "sector" in climbNamesTask.keeps

  test "the climbs of the activities not looked at are found, and said; a second time there is nothing":
    let s = fresh("work")
    defer:
      s.close()
    discard s.addActivity("a")
    discard s.addActivity("b")
    check s.db.scalar(int, "select count(*) from climbs_done") == 0
    discard effortsTask.run(s, ctx)
    let first = climbsTask.run(s, ctx)
    check first.len == 1 and
      first[0].text == "found climbs in 2/2 activities · climbs 0 · efforts 0"
    check s.db.scalar(int, "select count(*) from climbs_done") == 2
    check climbsTask.run(s, ctx).len == 0

  test "it shows how far it has got":
    let s = fresh("show")
    defer:
      s.close()
    discard s.addActivity("a")
    discard s.addActivity("b")
    var frames: seq[string]
    var shown = ctx
    shown.show = proc(p: Progress) {.closure, raises: [].} =
      frames.add progressLine(p, false).text
    discard effortsTask.run(s, ctx)
    discard climbsTask.run(s, shown)
    check frames.len >= 1
    check frames[^1] == "finding climbs in 2/2 activities · climbs 0 · efforts 0"
  test "activities not matched to the sectors wait, and say so":
    let s = fresh("unmatched")
    defer:
      s.close()
    discard s.addActivity("a")
    discard s.addActivity("b")
    let said = climbsTask.run(s, ctx)
    check said.len == 1 and
      said[0].text ==
      "the climbs of 2 activities wait for them to be matched to the climbs and segments"
    check s.db.scalar(int, "select count(*) from climbs_done") == 0

  test "nothing to work out: nothing is shown":
    let s = fresh("nothing")
    defer:
      s.close()
    discard s.addActivity("a")
    discard effortsTask.run(s, ctx)
    check climbsTask.run(s, ctx).len == 1
    var frames = 0
    var shown = ctx
    shown.show = proc(p: Progress) {.closure, raises: [].} =
      inc frames
    check climbsTask.run(s, shown).len == 0
    check frames == 0
  test "a climb with no name waits, offline, with nothing in the cache":
    let s = fresh("naming")
    defer:
      s.close()
    s.db.execute(
      """insert into sector(length_m, route)
      values (1000, GeomFromText('LINESTRING Z(-70.60 -33.40 10, -70.59 -33.40 100)', 4326))"""
    )
    s.db.climbOfLast(90.0, 9.0, some("4"))
    check s.db.scalar(int, "select count(*) from sector where name is null") == 1
    check climbNamesTask.run(s, ctx).len == 0
    # (offline, with nothing in the test cache: not named, and not marked as having no name near; the names are tested in
    # test_naming.nim)
    check s.db.scalar(int, "select count(*) from sector where name is null") == 1
