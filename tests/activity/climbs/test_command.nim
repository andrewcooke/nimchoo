import std/[sequtils, strutils, times, unittest]
import nimchoo/core/[errors, globals, ids, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/activity/climbs/[climbvalues, found, params, sectorkind]
import nimchoo/pkg/activity/climbs/command as climbsCommand
import nimchoo/pkg/activity/sectors/[found, listing]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[climbdata, rooms, styles, testglobals, userdata]

proc climbs(path: string, args: varargs[string], user = ""): int =
  climbsCommand.run(testGlobals(path, user), @args)

suite "nch climbs":
  test "help, and a bad option":
    check climbsCommand.run(Globals(), @["--help"]) == exitOk
    check climbsCommand.run(Globals(), @["--bogus"]) == exitUsage
    check climbsCommand.run(Globals(), @["extra"]) == exitUsage

  test "an empty selection is said, with what to do, and is not an error":
    let s = fresh("command-empty")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    let path = s.path
    s.close()
    check climbs(path) == exitOk
    # ... and the catalogue is there to list, and the climbs were worked out on the way
    check climbs(path, "--all") == exitOk
    let again =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      again.close()
    check again.count("sector") == 1 and again.count("climbs_done") == 1

  test "the climbs of the selected activities (--ridden), kept as the climbs selection":
    let s = fresh("command-selected")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = s.userId,
    )
    let path = s.path
    s.close()
    check climbs(path) == exitOk # (no climbs are selected: a note)
    check climbs(path, "--all") == exitOk
    check climbsCommand.run(testGlobals(path), @["--ridden", "--select"]) == exitOk
    let chosen =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    check chosen.count("sector_selection") == 1
    chosen.close()
    check climbs(path) == exitOk
    check climbsCommand.run(testGlobals(path), @["-v"]) == exitOk
    check climbsCommand.run(testGlobals(path), @["--everyone", "-v"]) == exitOk
    # --within finds within the climbs selection (and --select then keeps what it found); --also adds
    check climbsCommand.run(
      testGlobals(path), @["--categories", "hc", "--within", "--select"]
    ) == exitOk
    let narrowed =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    check narrowed.count("sector_selection") == 0 # (the climb is no HC)
    narrowed.close()
    check climbsCommand.run(testGlobals(path), @["--ridden", "--also", "--select"]) ==
      exitOk
    let added =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    check added.count("sector_selection") == 1
    added.close()

  test "--names looks at all the climbs; a text that no climb has is refused, as `activities --climbs` refuses it":
    let s = fresh("command-name")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    let path = s.path
    s.close()
    check climbsCommand.run(testGlobals(path), @["--names", "not yet named"]) == exitOk
      # (nothing is selected)
    check climbsCommand.run(testGlobals(path), @["--names", "nonesuch"]) == exitFailure

  test "--all --delete: nothing without -y; with -y the climbs and their efforts go, the rides stay, and they come back":
    let s = fresh("command-delete")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    let path = s.path
    s.close()
    check climbs(path, "--all") == exitOk # (works the climbs out)
    check climbs(path, "--all", "--delete") == exitFailure
    let before =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    check before.count("sector") == 1
    before.close()
    check climbsCommand.run(testGlobals(path), @["--all", "--delete", "-y"]) == exitOk
    let after =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    check after.count("sector") == 0 and after.count("effort") == 0 and
      after.count("climbs_done") == 0
    check after.count("activity") == 1
    after.close()
    check climbs(path, "--all") == exitOk # (and they are worked out again)
    let again =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      again.close()
    check again.count("sector") == 1
    check climbsCommand.run(testGlobals(path), @["--delete", "-y"]) == exitUsage

  test "a selection with no climbs in it is not an error":
    let s = fresh("command-none")
    addRide(s, "default", "flat", 1_000_000, 5.0, @[0.0, 5.0, 10.0])
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = s.userId,
    )
    let path = s.path
    s.close()
    check climbs(path) == exitOk

  test "no climbs found yet is not an error either":
    let s = fresh("command-nothing")
    let path = s.path
    s.close()
    check climbs(path, "--all") == exitOk

  test "it works for the user named before the command":
    let s = fresh("command-user")
    addUser(s.path, "bob")
    addRide(s, "bob", "two", 2_000_000, 4.0, eastbound(4.0))
    let bob = UserId(s.db.scalar(int64, "select id from user where name = 'bob'"))
    s.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = bob,
    )
    let path = s.path
    s.close()
    check climbs(path, user = "bob") == exitOk
    check climbs(path) == exitOk # the default user selected nothing: a note

suite "nch climbs: the values":
  test "a value's range finds the climbs; around the one selected (previous) or the one ridden last (latest)":
    let s = fresh("command-values")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    let path = s.path
    s.close()
    check climbs(path, "--all") == exitOk # (the climbs worked out)
    let st =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let values = climbValues(st)
    proc search(args: varargs[string]): Found =
      let p = params.parseArgs(@args, values)
      doAssert p.kind == pkOk, p.why.plainText
      foundClimbs(st, p.params.list.criteria)

    check search("--gain", "10m..").ids.len == 1
    check search("--gain", "10km..").ids.len == 0
    check search("--efforts", "2..").ids.len == 1 and
      search("--efforts", "3..").ids.len == 0
    let latest = search("--gain", "latest~1%")
    check latest.ids.len == 1 and latest.notes[0].startsWith("latest: ")
    expect StoreError:
      discard search("--gain", "previous~1%") # (no climb is selected)
    st.db.execute(
      "insert into sector_selection(user_id, sector_id, n) select :userId, id, (select count(*) from sector_selection where user_id = :userId) + row_number() over (order by id) - 1 from sector",
      userId = st.userId,
    )
    check search("--length", "previous~1%").ids.len == 1

  test "a value used that the description lacks is a column (the efforts), with its total":
    let s = fresh("command-columns")
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    let path = s.path
    s.close()
    check climbs(path, "--all") == exitOk
    let st =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let values = climbValues(st)
    let extra = columnsOf(values, @["efforts"]).filterIt(not it.shown)
    check extra.mapIt(it.name) == @["efforts"]
    let ids = foundClimbs(st, ClimbCriteria()).ids
    let lines = summaryLines(
      climbKind,
      summaries(st, climbKind, ids, extra),
      false,
      false,
      utc(),
      200,
      getTime(),
      extra,
    ).lines
    check lines[0].plainText.contains("gradient  efforts  ")
    check unlinedCells(lines[1].plainText)[5] == "2" # (after the description)
    check totalsText(st, climbKind, columnsOf(values, @["efforts"]), ids) ==
      "; efforts 2"
    check totalsText(st, climbKind, columnsOf(values, newSeq[string]()), ids) == ""
      # (gain, length, gradient: no total)
