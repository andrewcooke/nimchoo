import std/[nre, options, sequtils, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/importer/[importer, riding]
import nimchoo/pkg/spine/series/stored
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/[countries, lookup, suggest]
import nimchoo/pkg/activity/activities/[activityvalues, criteria, sorting]
import nimchoo/pkg/activity/climbs/work
import nimchoo/pkg/activity/climbs/criterion as climbsCriterion
import nimchoo/pkg/activity/tags/tag
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/sources

## The queries that run for every file, every ride or every cell must find their rows through an index (a primary key,
## a unique key, or the spatial index), never by reading a whole table: one that does is correct on a test database and
## takes minutes on a real one.  SQLite says how it will run a query (`explain query plan`); a line that starts with
## SCAN, other than the spatial index and the lists of ids, is a table read from start to end.

proc plan(db: DbConn, text: string): seq[string] =
  let s = prepareStmt(db, "explain query plan " & text)
  for r in fetchAll[tuple[id, parent, unused: int, detail: string]](s):
    result.add r.detail

func scans(plan: seq[string]): seq[string] =
  ## The lines of the plan that read a table through, which are not the spatial index, a list of ids, or the rows of a subquery
  ## that the plan has made (a `CO-ROUTINE` or `MATERIALIZE` of the same name).
  var made: seq[string]
  for line in plan:
    for head in ["CO-ROUTINE ", "MATERIALIZE "]:
      if line.startsWith(head):
        made.add line[head.len .. ^1]
  for line in plan:
    if line.startsWith("SCAN ") and "SpatialIndex" notin line and "json_each" notin line and
        line[5 .. ^1] notin made:
      result.add line

func usesSpatialIndex(plan: seq[string]): bool =
  for line in plan:
    if "SpatialIndex" in line:
      return true

let st =
  openSession(":memory:", allFragments, access = allAccess, extensions = extensions)

suite "query plans: no query reads a whole table":
  test "the check can fail: a column with no index is a scan":
    check scans(plan(st.db, "select id from activity where distance_m = 1")).len == 1
  test "every table and column a spatial query names has a spatial index (a view's name finds nothing, silently)":
    let indexed = st.db.query(
      string,
      "select lower(f_table_name) || '.' || lower(f_geometry_column) from geometry_columns where spatial_index_enabled = 1",
    )
    var named: seq[string]
    for src in sources("src"):
      for m in src.text.findIter(
        re"""(?:inBox|boxMeetsSql)\(\s*[^,]+,\s*"(\w+)",\s*"(\w+)""""
      ):
        named.add m.captures[0] & "." & m.captures[1]
    check named.len >= 6
      # (every call names them as literals: one that does not is missed)
    for n in named:
      checkpoint n
      check n in indexed
  test "a spatial query asks the spatial index, and reads no table through":
    for (what, text) in [
      ("features in a box", featuresInBoxSql),
      ("features around a point", featuresAroundSql),
      ("the countries of a cell", countriesInCellSql),
    ]:
      let p = plan(st.db, text)
      checkpoint what
      check usesSpatialIndex(p)
      check scans(p).len == 0
  test "the climbs a ride may have gone over, and the rides over a climb, are found through the cell index":
    for (what, text) in [
      ("the segments a ride may have gone over", segmentsThroughSql),
      ("the rides that may have gone over a segment", ridesThroughSql),
    ]:
      let p = plan(st.db, text)
      checkpoint what
      check scans(p).len == 0
      check p.anyIt(
        "USING COVERING INDEX segment_gate_cell_cell" in it or
          "USING INDEX route_cell_cell" in it or
          "USING COVERING INDEX route_cell_cell" in it
      )
  test "what runs for each file or activity finds its rows by key":
    for (what, text) in [
      ("is the file known", knownFileSql),
      ("the riding of an activity", ridingSql),
      ("the breaks of an activity", breaksSql),
      (
        "the selection of a user",
        "select activity_id from activity_selection where user_id = ?",
      ),
      (
        "the cells read",
        "select count(*) from coverage where country = ? and cell_lon = ? and cell_lat = ?",
      ),
      ("a reading of an activity", stored.headSql),
      ("the arrays of a reading", stored.arraysSql),
      (
        "the efforts on a climb",
        "select e.elapsed_s from effort e where e.segment_id = ?",
      ),
      ("what was seen of a user", "select path from seen_file where user_id = ?"),
    ]:
      checkpoint what
      check scans(plan(st.db, text)).len == 0
  test "the criteria of a listing, each alone and all together":
    let tags =
      Resolved(kind: rtTags, tags: @[parsePattern("sport:cycling*").pattern.get])
    let names =
      Resolved(kind: rtNames, typed: @["toyo"], exact: @["Providencia / El Toyo"])
    let paths = Resolved(kind: rtPaths, paths: @["bowman"])
    let from1 = Resolved(kind: rtFrom, lat: 38.7, lon: -9.1, km: 5.0)
    let near1 = Resolved(kind: rtNear, lat: 38.7, lon: -9.1, km: 1.0)
    let all = @[
      tags,
      names,
      Resolved(kind: rtStarts, spans: @[parseClockSpan("2018..").get], clock: ckLocal),
      paths,
      Resolved(
        kind: rtValue,
        asked: Asked(
          value: Value(sql: distanceValue().sql),
          range: some(NumRange(lo: some 1.0, hi: some 2.0)),
        ),
        slot: "d",
      ),
      Resolved(
        kind: rtValue,
        asked: Asked(
          value: Value(sql: activeValue().sql), range: some(NumRange(lo: some 1.0))
        ),
        slot: "a",
      ),
      Resolved(
        kind: rtStarts,
        spans: @[parseClockSpan("06:00..09:00").get],
        clock: ckUtc,
        own: true,
      ),
      Resolved(kind: rtGps, gps: gpsWith),
      Resolved(kind: rtDuplicates),
      from1,
      near1,
    ]
    let each: seq[(string, seq[Resolved], bool)] = @[
      ("none", @[], false),
      ("tags", @[tags], false),
      ("names", @[names], false),
      ("paths", @[paths], false),
      (
        "a range",
        @[
          Resolved(
            kind: rtValue,
            asked: Asked(
              value: Value(sql: distanceValue().sql),
              range: some(NumRange(lo: some 1.0)),
            ),
            slot: "d",
          )
        ],
        false,
      ),
      ("no gps", @[Resolved(kind: rtGps, gps: gpsWithout)], false),
      ("duplicates", @[Resolved(kind: rtDuplicates)], false),
      (
        "starts",
        @[
          Resolved(
            kind: rtStarts,
            spans: @["2018", "2020-02-03"].mapIt(parseClockSpan(it).get),
            clock: ckLocal,
          )
        ],
        false,
      ),
      ("from", @[from1], true),
      (
        "from, across the date line",
        @[Resolved(kind: rtFrom, lat: -17.0, lon: 179.9, km: 50.0)],
        true,
      ),
      ("near (a route passing)", @[near1], true),
      (
        "near, across the date line",
        @[Resolved(kind: rtNear, lat: -17.0, lon: 179.9, km: 50.0)],
        true,
      ),
      ("all", all, true),
    ]
    # (inverted, and limited: the newest 3, the oldest 3)
    check scans(plan(st.db, matchSql(UserId(1), all, invert = true).text)).len == 0
    for kind in [lkFirst, lkLast]:
      check scans(
        plan(
          st.db,
          matchSql(
            UserId(1),
            @[],
            limit = some(Limit(kind: kind, count: 3, order: defaultActivityOrder)),
          ).text,
        )
      ).len == 0
    # (a criterion that another package offers: the climbs; its condition is joined by `and`)
    let climbs = Resolved(kind: rtCondition, condition: onClimbs(@[1'i64]))
    check scans(plan(st.db, matchSql(UserId(1), all & climbs).text)).len == 0
    check scans(plan(st.db, matchSql(UserId(1), @[climbs]).text)).len == 0
    for (what, filters, spatial) in each:
      let p = plan(st.db, matchSql(UserId(1), filters).text)
      checkpoint what
      check scans(p).len == 0
      if spatial:
        check usesSpatialIndex(p)
