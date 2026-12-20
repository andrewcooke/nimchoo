## The listing of a kind of sector (src/nimchoo/pkg/activity/sectors/listing.nim), on climbs.

import std/[sequtils, strutils, times, unittest]
import nimchoo/core/[errors, line, tabular]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/sectorkind
import nimchoo/pkg/activity/sectors/[byname, display, listing]
import ../../support/[climbdata, rooms, styles, userdata]

proc ridden(s: Session): seq[int64] =
  ## The climbs the selected activities went up (`--ridden`).
  foundClimbs(s, climbCriteria(ridden = true)).ids

proc world(name: string): Session =
  ## The default user rode at 5 and at 6 m/s, bob at 4 m/s; only the slowest-but-one ride is selected.
  let s = fresh(name)
  addUser(s.path, "bob")
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "bob", "two", 2_000_000, 4.0, eastbound(4.0))
  addRide(s, "default", "three", 3_000_000, 6.0, eastbound(6.0))
  discard workOut(s)
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity where start_epoch = 1000000",
    userId = s.userId,
  )
  s

suite "listing: from the tables":
  test "the selection chooses the climbs, not the attempts: every attempt of the user counts":
    let s = world("attempts-selection")
    defer:
      s.close()
    let ids = ridden(s)
    check ids.len == 1
    let sums = summaries(s, climbKind, ids)
    check sums[0].attempts.len == 2
      # the selected ride and the other, which is not selected
    check sums[0].attempts[0].activity.startT.int64 == 1_000_000 # (oldest first)
  test "nothing is selected: no climbs; a retired climb is hidden":
    let s = world("attempts-none")
    defer:
      s.close()
    s.db.execute("delete from activity_selection")
    check ridden(s).len == 0
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = s.userId,
    )
    check ridden(s).len == 1
    s.db.execute("update sector set retired = 1")
    check ridden(s).len == 0
    expect StoreError: # (retired: not found by --names)
      discard named(s, climbKind, @["not yet named"])
let now = fromUnix(10_000_000)
  # (1970-04-26: every ride of the world is in the twelve months before it)

suite "listing: the lines":
  test "the summary of the user's attempts: the best of the selected rides in the selection's colour":
    let s = world("lines-own")
    defer:
      s.close()
    let rows = summaries(s, climbKind, ridden(s))
    let lines =
      summaryLines(climbKind, rows, zone = utc(), room = 120, now = now).linesOf
    let table = lines.texts
    check table.len == 2 # (the headings, the climb)
    check table[0].startsWith("climb") and table[0].endsWith("attempts")
    var at = 0
    for h in ["best selected", "all", "12m", "..all", "..12m", "attempts"]:
      check table[0].find(h, at) > at
      at = table[0].find(h, at)
    # the selected ride is the slower of the two (1970-01-12); of all time and of the twelve months up to `now`, the best
    # is the faster (1970-02-04) and the selected is second; up to the selected one there is only it.  The number of
    # attempts is last.
    check table[1].startsWith(notYetNamed)
    let cells = unlinedCells(table[1])
    check cells[^9 .. ^1] ==
      @[cells[^9], "2/2", cells[^7], "2/2", cells[^5], "1/1", cells[^3], "1/1", "2"]
    check cells[^9].endsWith("1970-02-04") and cells[^7].endsWith("1970-02-04")
    check cells[^5].endsWith("1970-01-12") and cells[^3].endsWith("1970-01-12")
    check cells[^10].endsWith("1970-01-12") # (the best selected)
    # (the best selected and the ranks, in the selection's colour; the bests are not)
    var selectedRuns: seq[string]
      # (the runs of text in the selection's colour, a unit's spans and all)
    var inRun = false
    for sp in lines[1].unfilled:
      let selected = styleName"select" in sp.styles
      if selected and inRun:
        selectedRuns[^1].add sp.text
      elif selected:
        selectedRuns.add sp.text
      inRun = selected
    check selectedRuns.mapIt(it.strip) == @[cells[^10], "2/2", "2/2", "1/1", "1/1"]
    check lines[0].unfilled.filterIt(styleOf(it) == "select").mapIt(it.text.strip) ==
      @["best selected", "rank", "rank", "rank", "rank"]
  test "a rank among three or more, of the first three, has its medal; a ride older than twelve months has no rank there":
    let s = world("lines-medals")
    defer:
      s.close()
    addRide(s, "default", "four", 4_000_000, 4.0, eastbound(4.0)) # (the slowest)
    discard workOut(s)
    let line = summaryLines(
      climbKind, summaries(s, climbKind, ridden(s)), utc(), 120, now
    ).linesOf[1]
    let silver = line.filterIt(styleOf(it) == "silver").mapIt(it.text.strip)
    check silver ==
      @["2/3", "2/3"]
        # (all time, and the twelve months: the selected is second of three)
    check line.unshaded.filterIt(styleOf(it) == "silver").allIt(
      it.styles[0] == anyStyle("select")
    )
    let later =
      summaryLines(
        climbKind, summaries(s, climbKind, ridden(s)), utc(), 120, fromUnix(34_000_000)
      ).linesOf[1].text
    let cells = unlinedCells(later)
    check cells[^6] == "-"
      # (no rank in the twelve months up to 1971-01-28: the selected ride is older)
    check cells[^7].endsWith("1970-02-04") # (the best of the two rides of those months)
    check cells[^8] == "2/3" # (of all time, still)

  test "no selected ride on the climb (found by --names): dashes in the selection's columns":
    let s = world("lines-none-selected")
    defer:
      s.close()
    s.db.execute("delete from activity_selection")
    let table = summaryLines(
      climbKind,
      summaries(s, climbKind, named(s, climbKind, @["not yet named"])),
      utc(),
      120,
      now,
    ).linesOf.texts
    # (no best selected, so no ranks, and nothing up to it; the bests of all time and of the twelve months stand)
    let cells = unlinedCells(table[1])
    check cells[^10 .. ^1] ==
      @["-", cells[^9], "-", cells[^7], "-", "-", "-", "-", "-", "2"]
    check cells[^9].endsWith("1970-02-04") and cells[^7].endsWith("1970-02-04")
  test "a climb you never rode: dashes":
    let s = world("lines-never")
    defer:
      s.close()
    s.db.execute("update file set user_id = (select id from user where name = 'bob')")
    let table = summaryLines(
      climbKind, summaries(s, climbKind, ridden(s)), utc(), 120, now
    ).linesOf.texts
    check table[1].endsWith("0") and unlinedCells(table[1])[^4 .. ^2] == @[
      "-", "-", "-"
    ]
