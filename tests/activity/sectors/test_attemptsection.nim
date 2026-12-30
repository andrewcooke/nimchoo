import std/[options, os, sequtils, strutils, times, unittest]
import nimchoo/core/[extension, ids, line, tabular]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, subjects, values]
import nimchoo/pkg/activity/climbs/[climbvalues, sectorkind]
import nimchoo/pkg/activity/sectors/[attemptsection, chosen, kinds, listing, sorting]
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, pieces, userdata]

let dir = getTempDir() / "nch-test-sectors-attempts"

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc effort(s: Session, sector: int64, ride: ActivityId, at, elapsed: float) =
  s.db.execute(
    """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
       values (:sector, :ride, :at, :finish, :elapsed, 0)""",
    sector = sector,
    ride = ride,
    at = at,
    finish = at + elapsed,
    elapsed = elapsed,
  )

proc world(name: string): (Session, seq[ActivityId]) =
  ## Two climbs, "Cuesta" (1) and "Alto" (2), and three rides ("ride 1" ...), every one selected but the first; the
  ## rides went up the Cuesta, the second twice.
  let s = fresh(name)
  for tag in ["a", "b", "c"]:
    fill(s, tag)
  s.db.execute("update activity_all set name = 'ride ' || id")
  let rides = s.db.query(ActivityId, "select id from activity order by id")
  s.db.execute(
    "delete from activity_selection where activity_id = :ride", ride = rides[0]
  )
  s.db.execute("insert into sector(length_m, name) values (1500, 'Cuesta')")
  s.db.climbOfLast(120.0, 8.0)
  s.db.execute("insert into sector(length_m, name) values (900, 'Alto')")
  s.db.climbOfLast(60.0, 6.7)
  let recent = getTime().toUnixFloat - 30 * 86400.0
  s.effort(1, rides[0], recent, 100)
  s.effort(1, rides[1], recent + 86400, 90)
  s.effort(1, rides[1], recent + 86400 + 1000, 95) # (a second lap)
  s.effort(1, rides[2], recent + 2 * 86400, 80)
  (s, rides)

let section = attemptSection(climbKind)

suite "sectors: the selected sectors one by one, and the attempts on each":
  test "the selection in its order, each titled as its kind describes it":
    let (s, _) = world("picks")
    defer:
      s.close()
    s.replaceSelection(climbKind, @[2'i64, 1])
    let picks = pickSectors(s, climbKind)
    check picks.mapIt(it.id) == @[2'i64, 1]
    check picks.mapIt(it.label) ==
      @["Alto (0.9km, +60m, 6.7%)", "Cuesta (1.5km, +120m·4C, 8.0%)"]
    check picks.mapIt(it.short) == @["Alto", "Cuesta"]
    check picks.allIt(it.start.isNone) # (a climb has no time of its own)
  test "all of them, but the retired, in the kind's own order (the biggest climb first), whatever is selected":
    let (s, _) = world("all")
    defer:
      s.close()
    s.replaceSelection(climbKind, @[2'i64])
    check allSectors(s, climbKind).mapIt(it.id) == @[1'i64, 2]
    s.db.execute("update sector set retired = 1 where id = 1")
    check allSectors(s, climbKind).mapIt(it.id) == @[2'i64]
  test "some of them ranked by a key, in the order the summary sorts them by, either way, each once":
    let (s, _) = world("ranked")
    defer:
      s.close()
    let gain = sortingOf(keysOf(climbValues(extensions.get(valuePoint))), @["gain"]).get
    check rankSectors(s, climbKind, @[2'i64, 1], gain) == @[1'i64, 2]
    check rankSectors(s, climbKind, @[1'i64, 2], gain.reversed) == @[2'i64, 1]
  test "a kind's headings that sort are its own, each by a key of its subject; the ride by one of the activities":
    let values = extensions.get(valuePoint)
    let subjects = extensions.get(subjectPoint)
    for k in extensions.get(sectorKindPoint):
      checkpoint k.name
      let subject = subjects.filterIt(it.name == k.name)[0]
      for (heading, key) in k.sortedBy:
        check heading in k.headings
      # (and so does each value beside them, the efforts first of all: in the table of the window as in the command's)
      let shown = valuesOf(values, k.name).filterIt(it.shown)
      let (s, _) = world("columns-" & k.name)
      let table = sectorTable(s, k)
      s.close()
      check k.besideOf(shown).mapIt(it.name) == @["efforts"]
      check table.grid.headings.mapIt(it.text) == k.headings & @["efforts"]
      check table.sortedBy == k.sortedBy & @[("efforts", "efforts")]
      for (heading, key) in k.sortedBy:
        check sortingOf(subject.pick.get.sorts.keys(values), @[key]).isSome
    let activities = subjects.filterIt(it.name == "activities")[0]
    check sortingOf(activities.pick.get.sorts.keys(values), @["start"]).isSome
  test "each kind offers the section to the summary of its subject":
    let efforts = extensions.get(summarySectionPoint).filterIt(it.name == "efforts")
    check efforts.mapIt(it.subject) == @["activities", "climbs", "segments"]
    check section.subject == "climbs"
  test "the fastest first, each with its places, its ride, and the selected rides in colour":
    let (s, _) = world("attempts")
    defer:
      s.close()
    let ps = section.read(s, extensions, 1)
    check ps.linesIn[0].text == "efforts: 4 (1 gold·2 silver)"
    let table = ps[1].grid
    check table.headings.mapIt(it.text) ==
      @["time", "..all", "..12m", "all", "12m", "ride"]
    check table.rows.mapIt(it.cells[0 .. 4].mapIt(it.text)) ==
      @[
        @["1m20s@67.5kmh", "1/4", "1/4", "1/4", "1/4"],
        @["1m30s@60.0kmh", "1/2", "1/2", "2/4", "2/4"],
        @["1m35s@56.8kmh", "2/3", "2/3", "3/4", "3/4"],
        @["1m40s@54.0kmh", "1/1", "1/1", "4/4", "4/4"],
      ]
        # (the places are those the ride's efforts have in its own summary: back then, the lap after the first and
        # the ride after had not happened)
    check table.rows.mapIt(it.cells[5].text.split(" ")[^2 .. ^1].join(" ")) ==
      @["ride 3", "ride 2", "ride 2", "ride 1"] # (the second ride's two laps)
    check table.rows.mapIt(styleName"select" in it.styles) == @[true, true, true, false]
    let rides = ps[1].things.get
    let ids = table.rows.mapIt(it.id.get)
    check rides.subject == "activities" and rides.column == 5
    check ids.len == 4 and ids[1] == ids[2]
      # (the window opens the ride from its cell; the second ride's two laps)
    let sorts = section.read(s, extensions, 1)[1].sorts
    check sorts.mapIt(it.heading.column) ==
      @[1, 2, 3, 4, 5]
        # (each place, the ride; not the time, which `all` orders the same)
    check sorts[2].orders == some(Orders(better: @[0, 1, 2, 3], worse: @[3, 2, 1, 0]))
      # (`all`: the best first, as it is)
    check sorts[0].orders.get.better.len == 4 and
      sorts.allIt(it.heading.key.isNone or it == sorts[4])
    check sorts[4].heading.key == some("start") and sorts[4].orders.isNone
      # (by a key: the summary ranks it)
  test "a sector not ridden has no section":
    let (s, _) = world("none")
    defer:
      s.close()
    check section.read(s, extensions, 2).len == 0
