import std/[os, sequtils, unittest]
import nimchoo/core/[extension, globals, ids, markup]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/after
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/step
import nimchoo/pkg/activity/activities/imported
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/shims

let dir = getTempDir() / "nch-test-imported"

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

suite "selection: after an import":
  test "the point has the contribution":
    check extensions.get(afterImportPoint).anyIt(
      it.failed == selectNewActivities.failed
    ) # (others do their part too: climbs/test_imported.nim, altitude)

  test "the new activities replace the selection, and the report is in the colour of the selection":
    let s = fresh("replace")
    defer:
      s.close()
    let a = s.addActivity("a")
    let b = s.addActivity("b")
    let c = s.addActivity("c")
    let ctx = quietContext(Globals(offline: true))
    let first = selectNewActivities.run(s, @[ActivityId(a)], ctx)
    check first.len == 1 and first[0].line == ~"selected the <select new activity>"
      # (what was selected in the selection's style, the rest plain)
    let second = selectNewActivities.run(s, @[ActivityId(b), ActivityId(c)], ctx)
    check second.len == 1 and second[0].line == ~"selected the <select 2 new activities>"
    check s.db.query(int64, "select activity_id from activity_selection order by 1") ==
      @[b, c]

  test "an import that added nothing leaves the selection as it was, and says nothing":
    let s = fresh("nothing")
    defer:
      s.close()
    let a = s.addActivity("a")
    let ctx = quietContext(Globals(offline: true))
    discard selectNewActivities.run(s, @[ActivityId(a)], ctx)
    check selectNewActivities.run(s, @[], ctx).len == 0
    check s.db.query(int64, "select activity_id from activity_selection") == @[a]
