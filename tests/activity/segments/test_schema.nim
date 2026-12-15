import std/[options, os, unittest]
import nimchoo/core/errors
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[climbrows, userdata]

let dir = getTempDir() / "nch-test-climbs-schema"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

suite "segments: the tables":
  test "a segment has a route with altitude and a spatial index":
    let s = fresh("route")
    defer:
      s.close()
    s.db.execute(
      """insert into segment(length_m, found_epoch, route)
                    values (2960, 1000000, GeomFromText('LINESTRING Z(10 20 100, 10.01 20 105, 10.02 20 110)', 4326))"""
    )
    s.db.climbOfLast(118.4, 4.0, some("4"))
    check s.db.scalar(int, "select NumPoints(route) from segment") == 3
    check s.db.scalar(float, "select ST_Z(PointN(route, 3)) from segment") == 110.0
    check s.db.scalar(
      int, "select count(*) from pragma_table_info('segment') where name = 'kind'"
    ) == 0 # (dropped, never used)
    # the spatial index finds it by a box
    check s.db.scalar(
      int,
      """select count(*) from segment where id in (select ROWID from SpatialIndex
        where f_table_name = 'segment' and f_geometry_column = 'route' and
              search_frame = BuildMbr(9.9, 19.9, 10.1, 20.1))""",
    ) == 1
    check s.db.scalar(
      int,
      """select count(*) from segment where id in (select ROWID from SpatialIndex
        where f_table_name = 'segment' and f_geometry_column = 'route' and
              search_frame = BuildMbr(50, 50, 51, 51))""",
    ) == 0

  test "a segment has a name, null until it is named, and never blank; its number is null until then too":
    let s = fresh("name")
    defer:
      s.close()
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    check s.db.scalar(
      int,
      "select count(*) from pragma_table_info('segment') where name = 'name_checked'",
    ) == 0
    check s.db.scalar(
      int, "select count(*) from segment where name is null and name_n is null"
    ) == 1
    for blank in ["", "  "]:
      expect StoreError:
        s.db.execute("update segment set name = :name", name = blank)
    s.db.execute("update segment set name = 'Cerro Calan'")
    check s.db.scalar(string, "select name from segment") == "Cerro Calan"

  test "a segment is not manual until it is made so":
    let s = fresh("manual")
    defer:
      s.close()
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    check s.db.scalar(int, "select manual from segment") == 0
    s.db.execute("update segment set name = 'Mi cerro', manual = 1")
    check s.db.scalar(int, "select manual from segment") == 1

  test "efforts go with their ride or with their segment, and the segment stays when the ride goes":
    let s = fresh("cascade")
    defer:
      s.close()
    fill(s, "mine") # a file, an activity, ...
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    s.db.execute("insert into segment(length_m) values (2000)")
    s.db.climbOfLast(100.0, 5.0)
    let a = s.db.scalar(int64, "select id from activity")
    for segment in [1, 2]:
      s.db.execute(
        "insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m) values (:segmentId, :activityId, 10.5, 70.5, 60, 100)",
        segmentId = segment,
        activityId = a,
      )
    s.db.execute(
      "insert into efforts_done(activity_id) values (:activityId)", activityId = a
    )
    check s.count("effort") == 2 and s.count("efforts_done") == 1
    s.db.execute("delete from segment where id = 2")
    check s.count("effort") == 1 # the segment's efforts go with it
    s.db.execute("delete from file")
      # the ride goes (file, then activity, then what refers to it)
    check s.count("effort") == 0 and s.count("efforts_done") == 0
    check s.count("segment") == 1 # ... and the segment stays

  test "a lap is another effort; the same pass is not recorded twice":
    let s = fresh("laps")
    defer:
      s.close()
    fill(s, "mine")
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(50.0, 5.0)
    let a = s.db.scalar(int64, "select id from activity")
    s.db.execute(
      "insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m) values (1, :activityId, 10.5, 70.5, 60, 100)",
      activityId = a,
    )
    s.db.execute(
      "insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m) values (1, :activityId, 900.5, 960.5, 60, 4100)",
      activityId = a,
    )
    check s.count("effort") == 2
    expect StoreError:
      s.db.execute(
        "insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m) values (1, :activityId, 10.5, 71, 60.5, 100)",
        activityId = a,
      )
