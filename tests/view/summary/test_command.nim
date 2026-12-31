import std/[algorithm, options, os, sequtils, strutils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ui/[inset, laidout, vocabulary]
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, subjects]
import nimchoo/pkg/view/summary/[blocks, command]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbrows, shims]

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
  ## What `nch` prints (no terminal, `--no-window`).
  let c = choose(g, defaultSubject)
  var picks: seq[Pick]
  s.reading:
    picks = c.picking.selection(s)
  printedLines(s, c, picks, room(120)).mapIt(it.text)

suite "nch: the subjects and their things":
  test "the activities one by one: the selected in the selection's order, or all, the newest first":
    let s = world("picks")
    defer:
      s.close()
    s.db.execute(
      "delete from activity_selection where activity_id = (select min(id) from activity)"
    )
    let picking = choose(g, defaultSubject).picking
    var selected, all: seq[Pick]
    s.reading:
      selected = picking.selection(s)
      all = picking.all(s)
    check selected.len == 1
    check all.len == 2 and all[0].name > all[1].name # (each begins with its date)
  test "a table sorted by a key opens its things in that order, or the other way round":
    let s = world("sorted")
    defer:
      s.close()
    func labels(picks: seq[Pick]): seq[string] =
      picks.mapIt(it.label)

    var byDistance, reversed, all, selection: seq[Pick]
    let c = choose(g, defaultSubject, some(("distance", false)))
    let r = choose(g, defaultSubject, some(("distance", true)))
    s.reading:
      selection = c.picking.selection(s)
      byDistance = pagesOf(s, c, all = false)
      reversed = pagesOf(s, r, all = false)
      all = pagesOf(s, c, all = true)
    check byDistance.labels == reversed.labels.reversed
    check all.labels == byDistance.labels
    check byDistance.labels.anyIt("long" in it) and "long" in byDistance[0].label
    check selection.len == 2
    var ranked, worse: seq[int64]
    let order = c.order.get
    s.reading:
      ranked = c.picking.sorts.rank(s, selection.mapIt(it.id), order)
      worse = c.picking.sorts.rank(s, selection.mapIt(it.id), order.reversed)
    check ranked == byDistance.mapIt(it.id) and worse == ranked.reversed
      # (a table sorted by a key, in the window, in the order of the summary it opens)
  test "the sections are in the order the packages are built: the ride before its efforts":
    check choose(g, defaultSubject).sections.mapIt(it.name) ==
      @["ride", "profile", "bests", "efforts", "zones", "ff"]
  test "the page of the subjects: each with a summary, how many it has and how many are selected, then all its things, the selected in the selection's colour":
    let s = world("home")
    defer:
      s.close()
    s.db.execute(
      "delete from activity_selection where activity_id = (select min(id) from activity)"
    )
    let home = homeSections(g, s)
    check home.mapIt(it.name) ==
      @["activities", "tags", "bests", "climbs", "segments"]
        # (the one `nch` opens on first, then as they are contributed; not ff: it has no summary)
    check home[0].pieces[0].lineOf.text == "activities: 2 (1 selected)"
    let table = home[0].pieces[1]
    check table.things.get.subject == "activities"
    check table.grid.rows.len == 2
    check table.grid.headings.mapIt(it.text) ==
      @["activity", "start", "sport", "distance", "active"]
    check table.grid.rows[0].cells[0].text.len > 0
    check table.grid.rows.mapIt(selectedStyle in it.styles) ==
      @[true, false]
        # (the newest first, its own order: "short", then "long", no longer selected)
    check home[3].pieces[0].lineOf.text == "climbs: 0 (0 selected)"
    for k in [1, 2]:
      # (the tags and the bests are not selected themselves: they are those of the selected activities)
      check home[k].pieces[0].lineOf.text ==
        home[k].name & ": 0 (0 via activity selection)"
    check home[3].pieces[1].grid.rows.len == 0

  test "the page of the subjects: each subject's table has all its things, in their order, and each heading sorts it by its key":
    let s = world("hometables")
    defer:
      s.close()
    s.db.execute("insert into sector(length_m, name) values (1500, 'Cuesta')")
    s.db.climbOfLast(120.0, 8.0)
    s.db.execute("insert into tag(name) values ('bike:a'), ('bike:b')")
    s.db.execute(
      "insert into activity_tag(activity_id, tag_id) select a.id, t.id from activity a, tag t where t.name = 'bike:b' or a.name = 'long'"
    )
    s.db.execute(
      "insert into best(activity_id, target, start_epoch, elapsed_s) select a.id, t.value, a.start_epoch, 900 from activity a, json_each('[0, 6]') t where t.value = 6 or a.name = 'long'"
    )
    let home = homeSections(g, s)
    for section in home:
      checkpoint section.name
      let picking = choose(g, section.name).picking
      let listed = picking.table(s)
      let ids = picking.all(s).mapIt(it.id)
      check listed.grid.rows.mapIt(it.id.get) == ids
      check section.pieces[1].sorts.len == listed.sortedBy.len
      for sort in section.pieces[1].sorts:
        let orders = sort.orders.get
        check orders.better.sorted == toSeq(0 .. ids.high)
        check orders.worse.sorted == orders.better.sorted
    check home[1].pieces[1].grid.rows.mapIt(it.cells.mapIt(it.text)) ==
      @[@["bike:a", "1"], @["bike:b", "2"]]
    check home[1].pieces[1].sorts[1].orders.get.better == @[1, 0] # (the most activities)
    check home[2].pieces[1].grid.rows.mapIt(it.cells[2].text) == @["1", "2"]
    check home[2].pieces[1].sorts[1].orders.get.better == @[1, 0] # (the most rides)
    check home[0].pieces[1].sorts[0].orders.get.better == @[1, 0] # (long, short)

  test "a small map: of the page's thing if it has one, whatever the row; otherwise of what the row names":
    let s = world("insets")
    defer:
      s.close()
    let ride = s.db.scalar(int64, "select min(id) from activity")
    let (page, row) =
      (Thing(subject: "climbs", id: 7), Thing(subject: "activities", id: ride))
    let own = insetsOf(g, s, some(page))
    check own.len == 1 and own[0].does == "a small map of it"
    func on(t: Option[Thing]): Pointed =
      Pointed(thing: t)
    check own[0].thingOf(on(some(row))) == some(page) and
      own[0].thingOf(on(none(Thing))) == some(page)
    for p in [none(Thing), some(Thing(subject: "tags", id: 1))]:
      # (the subjects', a tag's)
      let rows = insetsOf(g, s, p)
      check rows.len == 1 and rows[0].does == "a small map of what the row names"
      check rows[0].thingOf(on(some(row))) == some(row)
      check rows[0].thingOf(on(some(Thing(subject: "tags", id: 1)))).isNone
      check rows[0].thingOf(on(none(Thing))).isNone
      check rows[0].draw(row, none(seq[int64]), 1.0, 60, 12)(none(About)).lines.len > 0

suite "nch: what is shown":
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
    check lines[2] == "ride: 20.0km@1h00m·1h00m 20.0kmh·20.0kmh"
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
    for a in s.db.query(int64, "select id from activity"):
      s.db.addTag(a, "bike:cotic")
    let lines = s.shown
    check lines[6] == "tags: bike:cotic" # (straight after the ride's table, as folded)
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
    s.db.climbOfLast(120.0, 8.0)
    s.db.execute(
      """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
         select 1, id, start_epoch, start_epoch + 100, 100, 0 from activity where name = 'long'"""
    )
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:userId, 1, 0)",
      userId = s.userId,
    )
    let c = choose(g, "climbs")
    var picks: seq[Pick]
    s.reading:
      picks = c.picking.selection(s)
    let lines = printedLines(s, c, picks, room(120)).mapIt(it.text)
    check lines[0] == "Cuesta (1.5km, +120m·4C, 8.0%)"
    check lines[2] == "efforts: 1 (no medals)"
    check lines[4].splitWhitespace[0 .. 4] ==
      @["1m40s@54.0kmh", "1/1", "1/1", "1/1", "-"]
