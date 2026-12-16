## `--duplicates`, a criterion of `nch climbs`: the climbs that are near copies of another, among those searched.

import std/[algorithm, sequtils, times, unittest]
import nimchoo/core/[errors, line]
import nimchoo/pkg/library/groups/groups
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/[copies, found, params, sectorkind]
import nimchoo/pkg/activity/sectors/listing
import ../../support/[climbdata, climbrows, rooms, userdata]

proc twoCopies(name: string): Session =
  ## A long climb and a shorter one inside it, ridden by three rides (the shorter by all three).
  result = fresh(name)
  addRide(result, "default", "long", 1_000_000, 5.0, eastbound(5.0))
  addRide(result, "default", "short", 2_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
  addRide(result, "default", "short2", 3_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
  discard workOut(result)

suite "climbs: --duplicates":
  test "a climb whose route cannot be read is an error, not an empty route":
    let s = fresh("dupsdamaged")
    defer:
      s.close()
    s.db.execute("insert into sector(length_m) values (1000)")
    s.db.climbOfLast(100.0, 5.0)
    expect StoreError:
      discard foundClimbs(s, ClimbCriteria(duplicates: true))

  test "climbs that largely overlap are found, both of them":
    let s = twoCopies("dups")
    defer:
      s.close()
    check s.count("sector") == 2
    check foundClimbs(s, ClimbCriteria(duplicates: true)).ids.sorted == @[1'i64, 2]

  test "climbs far apart are not duplicates":
    let s = fresh("nodups")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "north", 2_000_000, 5.0, eastbound(5.0), northM = 5000.0)
    discard workOut(s)
    check s.count("sector") == 2
    check foundClimbs(s, ClimbCriteria(duplicates: true)).ids.len == 0

  test "one of two retired: neither is a duplicate of a climb searched; both retired, they are among the retired":
    let s = twoCopies("dupsretired")
    defer:
      s.close()
    s.db.execute("update sector set retired = 1 where id = 1")
    check foundClimbs(s, ClimbCriteria(duplicates: true)).ids.len == 0
    check foundClimbs(s, ClimbCriteria(duplicates: true, retired: true)).ids.len == 0
    s.db.execute("update sector set retired = 1")
    check foundClimbs(s, ClimbCriteria(duplicates: true, retired: true)).ids.sorted ==
      @[1'i64, 2]

  test "listed, near copies are together, the groups in the order of their first climb":
    let s = twoCopies("dupsgrouped")
    defer:
      s.close()
    addRide(s, "default", "north", 4_000_000, 5.0, eastbound(5.0), northM = 5000.0)
    discard workOut(s)
    check s.count("sector") == 3
    check groupedByCopies(s, @[1'i64, 3, 2]) == @[@[1'i64, 2], @[3'i64]]
    check groupedByCopies(s, @[3'i64, 2, 1]) == @[@[3'i64], @[2'i64, 1]]

  test "listed, each group of near copies is shaded as one":
    let s = twoCopies("dupsshaded")
    defer:
      s.close()
    addRide(s, "default", "north", 4_000_000, 5.0, eastbound(5.0), northM = 5000.0)
    discard workOut(s)
    let grouped = groupedByCopies(s, @[1'i64, 3, 2])
    let ids = grouped.concat
    let lines = summaryLines(
      climbKind,
      summaries(s, climbKind, ids),
      everyone = false,
      verbose = false,
      zone = utc(),
      room = 120,
      now = getTime(),
      groups = groupNumbers(ids, grouped),
    ).lines
    check lines[1 .. 3].mapIt(it.anyIt(styleName"alt" in it.styles)) ==
      @[false, false, true] # (the headings first)

  test "near copies marked as distinct are not duplicates, nor grouped":
    let s = twoCopies("dupsdistinct")
    defer:
      s.close()
    check copyPairs(s) == @[(a: 1'i64, b: 2'i64)]
    s.db.execute("insert into climb_distinct(lo_id, hi_id) values (1, 2)")
    check copyPairs(s).len == 0
    check foundClimbs(s, ClimbCriteria(duplicates: true)).ids.len == 0
