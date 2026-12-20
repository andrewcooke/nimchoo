import std/[algorithm, options, os, sequtils, strutils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, subjects]
import nimchoo/pkg/view/summary/[command, params]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/climbrows

let dir = getTempDir() / "nch-test-summary"
let g = Globals(fragments: allFragments, access: allAccess, extensions: extensions)

proc addActivity(s: Session, name: string, startT: int, distance: float) =
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
    userId = s.userId,
    name = name,
  )
  s.db.execute(
    """insert into activity_all(file_id, session, start_epoch, end_epoch, distance_m, name, riding_start_epoch,
        riding_end_epoch) select max(id), 0, :startT, :endT, :distance, :name, :startT, :endT from file""",
    startT = startT,
    endT = startT + 3600,
    distance = distance,
    name = name,
  )

proc world(name: string): Session =
  ## Two selected rides: "long" (50 km) on 1 July 2018 and "short" (20 km) on 2 July.
  removeDir(dir / name)
  result = openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )
  result.addActivity("long", 1530446400, 50000)
  result.addActivity("short", 1530532800, 20000)
  result.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
    userId = result.userId,
  )

proc shown(s: Session): seq[string] =
  ## What `nch summary` prints (no terminal, `--no-window`).
  let c = choose(g, none(string)).params
  var picks: seq[Pick]
  s.reading:
    picks = c.picking.selection(s, none(Sorting))
  printedLines(s, c, picks, room(120)).mapIt(it.text)

suite "nch summary: the command line":
  test "a subject, at most; --full is gone (`nch --no-window`)":
    check parseArgs(@[]).params.subject.isNone
    check parseArgs(@["activities"]).params == Params(subject: some("activities"))
    check parseArgs(@["--full"]).problem != ""
    check parseArgs(@["a", "b"]).problem != ""
  test "the activities one by one: the selected in the selection's order, or all (`--all`), the newest first":
    let s = world("picks")
    defer:
      s.close()
    s.db.execute(
      "delete from activity_selection where activity_id = (select min(id) from activity)"
    )
    let picking = choose(g, none(string)).params.picking
    var selected, all: seq[Pick]
    s.reading:
      selected = picking.selection(s, none(Sorting))
      all = picking.all(s, none(Sorting))
    check selected.len == 1
    check all.len == 2 and all[0].start.get > all[1].start.get
    check parseArgs(@["climbs", "--all"]).params ==
      Params(subject: some("climbs"), all: true)
  test "--sort orders the things by the subject's keys, --reverse the other way round; --reverse needs --sort":
    let s = world("sorted")
    defer:
      s.close()
    func labels(picks: seq[Pick]): seq[string] =
      picks.mapIt(it.label)

    var byDistance, reversed, all, selection: seq[Pick]
    let c = choose(g, none(string), @["distance"]).params
    let r = choose(g, none(string), @["distance"], reverse = true).params
    s.reading:
      selection = c.picking.selection(s, none(Sorting))
      byDistance = c.picking.selection(s, c.order)
      reversed = r.picking.selection(s, r.order)
      all = c.picking.all(s, c.order)
    check byDistance.labels == reversed.labels.reversed
    check all.labels == byDistance.labels
    check byDistance.labels.anyIt("long" in it) and "long" in byDistance[0].label
    check selection.len == 2
    var ranked, worse: seq[int64]
    let order = c.order.get
    s.reading:
      ranked = c.picking.rank(s, selection.mapIt(it.id), order)
      worse = c.picking.rank(s, selection.mapIt(it.id), order.reversed)
    check ranked == byDistance.mapIt(it.id) and worse == ranked.reversed
      # (a table sorted by a key, in the window, in the order of the summary it opens)
    check "'12m' is not a key to sort by" in choose(g, some("climbs"), @["12m"]).problem
    check parseArgs(@["--reverse"]).problem != ""
    check parseArgs(@["climbs", "--sort", "gain", "length", "--reverse"]).params ==
      Params(subject: some("climbs"), sortWords: @["gain", "length"], reverse: true)
  test "the subject must have sections":
    check choose(g, none(string)).params.subject.name == "activities"
    check choose(g, some("ff")).problem == "there is no summary of ff"
    check choose(g, some("nope")).problem.contains("nope")
  test "the sections are in the order the packages are built: the ride before its efforts":
    check choose(g, none(string)).params.sections.mapIt(it.name) ==
      @["ride", "bests", "efforts", "impulse", "zones"]

suite "nch summary: what is shown":
  test "each selected activity (the newest first), its title, then its sections in full":
    let s = world("full")
    defer:
      s.close()
    let lines = s.shown
    check lines.len == 13
    check lines[0].contains("short") and not lines[0].contains("km")
      # (the title says which ride: when, not how far; its place is the window's)
    check lines[1] == "" # (each section after a blank line, the first too)
    checkpoint "line 2: " & lines[2]
    check lines[2] == "ride 20.0km @ 1h00m,1h00m: 20.0kmh,20.0kmh"
    check lines[3 .. 5].mapIt(it.splitWhitespace) ==
      @[
        @["..all", "..12m", "all", "12m", "..all", "..12m"],
        @["distance", "2/2", "2/2", "2/2", "-", "70.0km", "70.0km"],
        @["elapsed", "1/2", "1/2", "1/2", "-", "2h00m", "2h00m"],
      ]
        # (the cells: how a table is laid out is `tabular`'s)
        # (the ride's places among the rider's; then the rider's totals up to the ride, its own included, the long
        # ride the day before: no ascent without the heights of the ground)
    check lines[6] == "" # (none after the table: this one is the page's end)
    checkpoint "line 7: " & lines[7]
    check lines[7].contains("long")
  test "the ride's tags on a line of their own, after the word and how many":
    let s = world("tags")
    defer:
      s.close()
    s.db.execute(
      """insert into activity_tag(activity_id, tag, folded)
         select id, 'bike:cotic', 'bike:cotic' from activity"""
    )
    let lines = s.shown
    check lines[6] == "tags 1: bike:cotic" # (straight after the ride's table, as folded)
  test "the order kept with the selection is the order of the pages":
    let s = world("order")
    defer:
      s.close()
    s.db.execute(
      "delete from activity_selection where user_id = :userId", userId = s.userId
    )
    s.db.execute(
      """insert into activity_selection(user_id, activity_id, n)
         select :userId, id, row_number() over (order by distance_m desc, id) - 1 from activity""",
      userId = s.userId,
    )
    let lines = s.shown
    check lines[0].contains("long") and lines[7].contains("short")
  test "the climbs: each selected climb, titled as its kind says, then the efforts on it":
    let s = world("climbs")
    defer:
      s.close()
    s.db.execute("insert into sector(length_m, name) values (1500, 'Cuesta')")
    s.db.climbOfLast(120.0, 8.0, some("3"))
    s.db.execute(
      """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
         select 1, id, start_epoch, start_epoch + 100, 100, 0 from activity where name = 'long'"""
    )
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:userId, 1, 0)",
      userId = s.userId,
    )
    let c = choose(g, some("climbs")).params
    var picks: seq[Pick]
    s.reading:
      picks = c.picking.selection(s, none(Sorting))
    let lines = printedLines(s, c, picks, room(120)).mapIt(it.text)
    check lines[0] == "Cuesta (3, 1.5km, +120m, 8.0%)"
    check lines[2] == "efforts 1: no medals"
    check lines[4].splitWhitespace[0 .. 4] == @["1m40s", "1/1", "1/1", "1/1", "-"]
