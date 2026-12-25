## The invariants (tests/support/invariants.nim) hold of a good small database
## and are caught when broken.  (`nimble invariants` runs them over a real one.)

import std/[os, strutils, unittest]
import db_connector/db_sqlite
import nimchoo/pkg/library/geo/cells
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, climbrows, invariants]

let dir = getTempDir() / "nch-test-invariants"

proc fresh(name: string): Session =
  createDir(dir)
  let path = dir / name & ".db"
  removeFile(path)
  result = openSession(path, allFragments, access = allAccess, extensions = extensions)
  let db = result.db
  db.execute(
    "insert into file(id, user_id, name, sha256, imported_epoch) values (1, :userId, 'a', 'x', 0)",
    userId = int64(result.userId),
  )
  db.execute(
    "insert into activity_all(id, file_id, session, start_epoch, end_epoch, start_place, riding_start_epoch, riding_end_epoch) values (1, 1, 0, 1000, 2000, '', 1000, 2000)"
  )
  db.execute(
    "insert into ride_break values (1, 1500, 1600, 'manual'), (1, 1700, 1750, 'pause')"
  )
  db.execute("insert into sector(id, length_m, name) values (1, 500, 'x')")
  db.climbOfLast(40.0, 8.0)
  db.execute("insert into efforts_done values (1)")

proc effort(db: DbConn, startT, finishT: int) =
  db.execute(
    "insert into effort values (1, 1, :startT, :finishT, :elapsedS, 0)",
    startT = startT,
    finishT = finishT,
    elapsedS = finishT - startT,
  )

suite "invariants":
  test "a good database violates none":
    let s = fresh("good")
    s.db.effort(1100, 1200)
    check violations(s.db) == newSeq[string]()
    s.close()

  test "an effort across a gap between stretches is found":
    let s = fresh("gap")
    s.db.effort(1400, 1700)
    let v = violations(s.db)
    check v.len == 1
    check v[0].startsWith("every effort lies within one stretch")
    s.close()

  test "an effort across a pause is no offence: a pause joins the stretch":
    let s = fresh("pause")
    s.db.effort(1650, 1800)
    check violations(s.db) == newSeq[string]()
    s.close()

  test "overlapping breaks, a missing climb decision and an orphan are found":
    let s = fresh("several")
    s.db.execute("update ride_break set end_epoch = 1720 where kind = 'manual'")
    s.db.execute("insert into sector(id, length_m) values (2, 500)")
    s.db.climbOfLast(40.0, 8.0)
    s.db.execute("pragma foreign_keys = off")
    s.db.putHeart(99, @[(UnixTime(1000), 70)])
    let v = violations(s.db).join("\n")
    check "the breaks of an activity have a length, do not overlap" in v
    check "every climb has a name decision" in v
    check "no foreign key points at nothing" in v
    s.close()

  test "visits that overlap, ones the positions do not give, and positions with no visits are found":
    let s = fresh("cells")
    let c = int64(cell(111974, 57907))
    s.db.putTrack(1, @[Coord(t: UnixTime(1000), lon: -70.65, lat: -33.45)])
    s.db.execute(
      "update activity_all set start_point = MakePoint(-70.65, -33.45, 4326), end_point = MakePoint(-70.65, -33.45, 4326) where id = 1"
    )
    check violations(s.db).join("\n").contains("exactly when it has positions")
    s.db.execute("insert into route_cell values (1, :c, 1000, 1000)", c = c)
    check violations(s.db) == newSeq[string]()
    s.db.execute("update route_cell set out_epoch = 1500")
    s.db.execute("insert into route_cell values (1, :c, 1400, 1600)", c = c)
      # (overlaps, and no sample at 1400)
    let v = violations(s.db).join("\n")
    check "visits of an activity to cells are in order and disjoint" in v
    check "are those of its stored positions" in v
    s.close()

  test "a climb with a route and no cells round its gates is found":
    let s = fresh("gates")
    s.db.execute(
      "insert into sector(id, length_m, name, route) values (7, 500, 'y', GeomFromText('LINESTRING Z(-70.6 -33.4 10, -70.59 -33.39 50)', 4326))"
    )
    s.db.climbOfLast(40.0, 8.0)
    check violations(s.db) == newSeq[string]()
    s.db.execute("delete from sector_gate_cell where sector_id = 7 and which = 1")
    check violations(s.db).join("\n").contains(
      "every climb with a route has the cells round both its gates"
    )
    s.close()
