import std/[sequtils, strutils, times, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/[attempts, found, params, report, work]
import nimchoo/pkg/activity/segments/display
import ../../support/[climbdata, rooms, styles, userdata]

proc ridden(s: Session): seq[int64] =
  ## The climbs the selected activities went up (`--ridden`).
  foundClimbs(s, ClimbCriteria(ridden: true)).ids

proc world(name: string): Session =
  ## The default user rode at 5 and at 6 m/s, bob at 4 m/s; only the slowest-but-one ride is selected.
  let s = fresh(name)
  addUser(s.path, "bob")
  addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
  addRide(s, "bob", "two", 2_000_000, 4.0, eastbound(4.0))
  addRide(s, "default", "three", 3_000_000, 6.0, eastbound(6.0))
  discard ensureClimbs(s)
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity where start_epoch = 1000000",
    userId = s.userId,
  )
  s

suite "attempts: from the tables":
  test "the selection chooses the climbs, not the attempts: every attempt of the user counts":
    let s = world("attempts-selection")
    defer:
      s.close()
    let ids = ridden(s)
    check ids.len == 1
    let sums = summaries(s, ids)
    check sums[0].attempts.len == 2
      # the selected ride and the other, which is not selected
    check sums[0].attempts[0].activity.startT.int64 == 1_000_000 and
      sums[0].attempts[0].rank == 2
    check sums[0].attempts[1].rank == 1 and sums[0].attempts[1].total == 2
  test "the leaderboard compares people's best times, not attempts":
    let s = world("attempts-riders")
    defer:
      s.close()
    let r = summaries(s, ridden(s))[0].riders
    check r.len == 2
    check r[0].user == "default" and r[0].rank == 1 and r[0].me and r[0].total == 2
      # (the 6 m/s ride)
    check r[1].user == "bob" and r[1].rank == 2 and not r[1].me
  test "equal times share a rank, and a person's best is the earlier of two equal rides":
    let s = fresh("attempts-ties")
    defer:
      s.close()
    addUser(s.path, "bob")
    addRide(s, "default", "late", 4_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "early", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "slow", 2_000_000, 4.0, eastbound(4.0))
    addRide(s, "bob", "same", 3_000_000, 5.0, eastbound(5.0))
    discard ensureClimbs(s)
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = s.userId,
    )
    let sum = summaries(s, ridden(s))[0]
    check sum.attempts.len == 3
    check sum.attempts[0].rank == 1 and sum.attempts[1].rank == 3 and
      sum.attempts[2].rank == 1 # (oldest first: early, slow, late)
    check sum.attempts[0].total == 3
    check sum.riders.len == 2 and sum.riders[0].rank == 1 and sum.riders[1].rank == 1
    check sum.riders[0].user == "default" and sum.riders[0].startT == 1_000_000
      # (equal best times: the earlier ride is the best, and the earlier rider is first)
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
    s.db.execute("update segment set retired = 1")
    check ridden(s).len == 0
    expect StoreError: # (retired: not found by --names)
      discard namedClimbs(s, @["unnamed"])
  test "--names: the climbs whose shown name holds the text, case and accents ignored":
    let s = world("attempts-name")
    defer:
      s.close()
    s.db.execute("update segment set name = 'Cuesta Chacabuco', manual = 1")
    check namedClimbs(s, @["chacabuco"]).len == 1
    check namedClimbs(s, @["CUESTA"]).len == 1
    try:
      discard namedClimbs(s, @["nothing", "cuesta"])
      check false
    except StoreError as e:
      check "'nothing'" in e.msg # (refused, as `activities --climbs` refuses it)
    s.db.execute("delete from activity_selection") # (the selection is not looked at)
    check namedClimbs(s, @["cuesta"]).len == 1
  test "--names: a number is text, found in a name, never a climb's id":
    let s = world("attempts-number")
    defer:
      s.close()
    let id = s.db.scalar(int64, "select id from segment")
    expect StoreError:
      discard namedClimbs(s, @[$id])
    s.db.execute("update segment set name = 'Ruta " & $id & "', manual = 1")
    check namedClimbs(s, @[$id]) == @[id] # (found by name now)

suite "attempts: matching typed names to climbs, the one rule":
  test "each text gets its climbs (none: no climb has it); retired ones only when asked":
    let s = world("attempts-rule")
    defer:
      s.close()
    s.db.execute("update segment set name = 'Cuesta Chacabuco', manual = 1")
    let id = s.db.scalar(int64, "select id from segment")
    check climbsNamed(s, @["chacabuco", "nothing"], retiredToo = false) ==
      @[("chacabuco", @[id]), ("nothing", newSeq[int64]())]
    s.db.execute("update segment set retired = 1")
    check climbsNamed(s, @["cuesta"], retiredToo = false)[0].ids.len == 0
    check climbsNamed(s, @["cuesta"], retiredToo = true)[0].ids == @[id]
    check climbsNamed(s, @["farellones 2"], retiredToo = true)[0].ids.len == 0

suite "attempts: the lines":
  test "the summary of the user's attempts: the best of the selected rides in the selection's colour; with -v the attempts":
    let s = world("lines-own")
    defer:
      s.close()
    let rows = summaries(s, ridden(s))
    let lines = summaryLines(
      rows, everyone = false, verbose = false, zone = utc(), room = 120
    ).lines
    let table = lines.texts
    check table.len == 2 # (the headings, the climb)
    check table[0].startsWith("climb") and table[0].endsWith("attempts") and
      "best selected" in table[0]
    check table[0].find("best") < table[0].find("best selected") and
      table[0].find("rank") < table[0].find("attempts")
    # the best (with its date) is the faster ride, from 1970-02; the selected ride is the slower of the two: its time and
    # date, and its rank (just the number) among the user's own attempts; the number of attempts is last
    check table[1].startsWith(unnamed)
    let cells = unlinedCells(table[1])
    check cells[^1] == "2" and cells[^2] == "2"
      # (attempts, then the rank of the selected one)
    check "1970-02-04" in table[1] and "1970-01-12" in table[1]
      # (the best, and the best selected)
    check lines[1]
      .filterIt(styleOf(it) == "select")
      .mapIt(it.text.strip)
      .join(" ")
      .contains("1970-01-12")
    check lines[1].filterIt(styleOf(it) == "select").mapIt(it.text.strip)[^1].endsWith(
      "2"
    )
    # (the selection's columns are side by side: one span, the line between them too, so that a background runs on)
    check lines[0].unfilled.filterIt(styleOf(it) == "select").mapIt(
      it.text.splitWhitespace.join(" ")
    ) == @["best selected rank"]
    check lines[1].unfilled.filterIt(styleOf(it) == "select").len == 1
    let long = summaryLines(rows, false, true, utc(), 120).lines.texts
    check long.len == 4 and long[0] == table[0] and long[1] == table[1]
    check summaryLines(rows, false, true, utc(), 120).attempts ==
      @[false, false, true, true] # (the headings, the climb, its two attempts)
    check long[2].strip.startsWith("1  ") and long[3].strip.startsWith("2  ") and
      " of " notin long[2]
    check long[2].startsWith("    ") and "1970-02-" in long[2]
    # the attempt of the selected ride (the slower, 1970-01) is in the selection's colour, the other is not
    let lines2 = summaryLines(rows, false, true, utc(), 120).lines
    check styleOf(lines2[2][1]) == "" and styleOf(lines2[3][1]) == "select" and
      "1970-01-12" in lines2[3].text
    # (where there is no colour, in brackets in the indent, so nothing moves)
    let marked = summaryLines(rows, false, true, utc(), room(120, dwPlain)).lines
    check marked[2].plainText == lines2[2].text
    check marked[3].plainText.startsWith("   [") and marked[3].plainText.endsWith("]") and
      marked[3].plainText[4 ..^ 2] == lines2[3].text[4 ..^ 1]
  test "no selected ride on the climb (found by --names): dashes in the selection's columns":
    let s = world("lines-none-selected")
    defer:
      s.close()
    s.db.execute("delete from activity_selection")
    let table = summaryLines(
      summaries(s, namedClimbs(s, @["unnamed"])), false, false, utc(), 120
    ).lines.texts
    check not table[1].contains("1970-01") and
      unlinedCells(table[1])[^3 .. ^1] == @["-", "-", "2"]
  test "with everyone: the people, never the personal rank":
    let s = world("lines-everyone")
    defer:
      s.close()
    let rows = summaries(s, ridden(s))
    let table = summaryLines(rows, true, false, utc(), 120).lines.texts
    check "riders" in table[0] and "fastest" in table[0] and "attempts" notin table[0]
    check table[1].endsWith("1 of 2") and "default" in table[1]
    let long = summaryLines(rows, true, true, utc(), 120).lines.texts
    check long.len == 4 and "default (you)" in long[2] and "bob" in long[3]
  test "a climb you never rode: dashes":
    let s = world("lines-never")
    defer:
      s.close()
    s.db.execute("update file set user_id = (select id from user where name = 'bob')")
    let table =
      summaryLines(summaries(s, ridden(s)), false, false, utc(), 120).lines.texts
    check table[1].endsWith("0") and unlinedCells(table[1])[^4 .. ^2] == @[
      "-", "-", "-"
    ]

suite "attempts: the climbs of given activities":
  test "the climbs of the activities named, not of the selection":
    let s = world("of-activities")
    defer:
      s.close()
    let all = s.db.query(ActivityId, "select id from activity")
    check climbsOfActivities(s, all).len == 1
    check climbsOfActivities(s, @[]).len == 0
    check climbsOfActivities(s, @[ActivityId(99999)]).len == 0
    s.db.execute("update segment set retired = 1")
    check climbsOfActivities(s, all).len == 0 # (a retired climb is hidden)
