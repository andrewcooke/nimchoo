import std/[os, tables, unittest]
import nimchoo/core/ids
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/segments/[edit, make, match, shown]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, paths, userdata]

let dir = getTempDir() / "nch-test-segments-make"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

let route = pathOf([(0.0, 0.0), (1000.0, 0.0)], 100.0, slope = 0.05)

suite "segments: making and deleting":
  test "a new segment has its route, length and when it was found, and no name nor number yet":
    let s = fresh("add")
    defer:
      s.close()
    let m = maker(s)
    let a = m.addSegment(s, 1000.0, 77, route)
    s.db.climbOfLast(50.0, 5.0)
    let b = m.addSegment(s, 1000.0, 78, route)
    s.db.climbOfLast(50.0, 5.0)
    check s.db.scalar(int, "select NumPoints(route) from segment where id = :a", a = a) ==
      route.lon.len
    check s.db.scalar(int64, "select found_epoch from segment where id = :b", b = b) ==
      78
    check s.db.scalar(
      int, "select count(*) from segment where name is null and name_n is null"
    ) == 2

  test "efforts are added once: one already there is kept":
    let s = fresh("efforts")
    defer:
      s.close()
    fill(s, "mine")
    let ride = s.db.scalar(ActivityId, "select id from activity")
    let m = maker(s)
    let id = m.addSegment(s, 1000.0, 0, route)
    s.db.climbOfLast(50.0, 5.0)
    let e = Effort(startT: 10.5, finishT: 70.5, startDist: 100.0)
    check m.addEfforts(id, ride, @[e, e]) == 2
    check s.count("effort") == 1

  test "deleting segments takes their efforts and kinds, and forgets the numbers no segment holds":
    let s = fresh("delete")
    defer:
      s.close()
    fill(s, "mine")
    let ride = s.db.scalar(ActivityId, "select id from activity")
    let m = maker(s)
    var ids: seq[int64]
    for name in ["Cuesta", "Cuesta", "Alto"]:
      ids.add m.addSegment(s, 1000.0, 0, route)
      s.db.climbOfLast(50.0, 5.0)
      setFoundName(s, ids[^1], name)
    discard m.addEfforts(ids[2], ride, @[Effort(startT: 1.0, finishT: 61.0)])
    check shownNames(s)[ids[1]] == "Cuesta₂"
    s.deleteSegments(@[ids[1], ids[2]])
    check s.count("segment") == 1 and s.count("climb") == 1 and s.count("effort") == 0
    check s.db.query(string, "select name from segment_name_number order by name") ==
      @["cuesta"] # (Alto's number is forgotten; Cuesta's highest, 2, is kept)
    let again = m.addSegment(s, 1000.0, 0, route)
    s.db.climbOfLast(50.0, 5.0)
    setFoundName(s, again, "Cuesta")
    check shownNames(s)[again] == "Cuesta₃"
