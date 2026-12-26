## `nch segments` (src/nimchoo/pkg/activity/segments/command.nim): the command of every kind of sector, with the
## segments' words and values and nothing of their own.

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[sort, values]
import nimchoo/pkg/activity/climbs/sectorkind
import nimchoo/pkg/activity/sectors/[found, kindcommand, listing, params, sorting]
import nimchoo/pkg/activity/segments/[command, sectorkind, segmentvalues]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[climbdata, climbrows, testglobals]

let segmentsValues = segmentValues(extensions.get(valuePoint))
  ## (as the command has them)

proc parse(args: varargs[string]): Parsed[Params[NoOwn]] =
  segmentCommand.parseArgs(@args, segmentsValues)

proc addSegment(s: Session, name: string, passes: seq[(int, float)]): int64 =
  ## A segment of this name, with an effort for each pass: (the ride, by the order of their starts; when it started).
  s.db.execute("insert into sector(length_m, name) values (1000, :name)", name = name)
  result = s.db.scalar(int64, "select max(id) from sector")
  s.db.execute(
    "insert into segment(sector_id, path) values (:id, :path)", id = result, path = name
  )
  let rides = s.db.query(int64, "select id from activity order by start_epoch")
  for (ride, at) in passes:
    s.db.execute(
      """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
          values (:id, :ride, :at, :at + 100, 100, 0)""",
      id = result,
      ride = rides[ride],
      at = at,
    )

proc world(name: string): tuple[s: Session, twice, everyone: int64] =
  ## Three rides; a segment two of them rode, one of them twice (three efforts, two rides), and one each of them rode
  ## once (three efforts, three rides); and a climb.
  let s = fresh(name)
  for (tag, start) in [("one", 1_000_000), ("two", 2_000_000), ("three", 3_000_000)]:
    addRide(s, "default", tag, start, 5.0, eastbound(5.0))
  let twice =
    s.addSegment("Mirador", @[(0, 1_000_100.0), (0, 1_000_900.0), (1, 2_000_100.0)])
  let everyone =
    s.addSegment("Pocuro", @[(0, 1_000_200.0), (1, 2_000_200.0), (2, 3_000_200.0)])
  s.db.execute("insert into sector(length_m, name) values (2000, 'Cuesta')")
  s.db.climbOfLast(100.0, 5.0)
  (s, twice, everyone)

suite "segments: the command line":
  test "every kind's, with no deleting and nothing of the climbs' own":
    check parse("--all").kind == pkOk
    check parse("--all", "--delete").kind == pkProblem
    check parse("--duplicates").kind == pkProblem
    check parse("--categories", "1").kind == pkProblem
    check parse("--distinct").kind == pkProblem
    let ranges = parse("--rides", "3..").params.list.criteria.sector.ranges
    check ranges.len == 1 and ranges[0].value.name == "rides"
    let usage =
      segmentCommand.usageText(room(120, dwPlain), segmentsValues).mapIt(it.plainText)
    check usage.anyIt("`ACTION`   is `--retire | --unretire | --auto`" in it)
    check not usage.anyIt("--delete" in it or "--duplicates" in it)
    check usage.anyIt("The default is `rides`" in it)

suite "segments: found":
  test "the most ridden first: rides, not efforts, by default; --sort efforts and --rides":
    let (s, twice, everyone) = world("segments-order")
    defer:
      s.close()
    check foundIn(s, segmentCommand, Criteria[NoOwn]()).ids == @[everyone, twice]
    let byEfforts = sortingOf(keysOf(segmentsValues), @["efforts", "name"])
    check byEfforts.isSome
    check foundIn(s, segmentCommand, Criteria[NoOwn](), order = byEfforts.get).ids ==
      @[twice, everyone] # (as many efforts: then by name)
    let some3 = parse("--rides", "3..").params.list.criteria
    check foundIn(s, segmentCommand, some3).ids == @[everyone]
    check totalsText(
      s, segmentKind, segmentsValues.filterIt(it.name == "efforts"), @[twice, everyone]
    ).plainText == "; efforts 6"

suite "segments: the command":
  test "--rename names a segment and never finds a climb; --retire hides only segments; nothing deletes them":
    let (s, twice, _) = world("segments-run")
    let path = s.path
    s.close()
    let g = testGlobals(path)
    check command.run(g, @["--names", "Cuesta", "--rename", "X"]) == exitFailure
    check command.run(g, @["--names", "Mirador", "--rename", "Mirador Alto"]) == exitOk
    check command.run(g, @["--names", "alto", "--retire"]) == exitOk
    check command.run(g, @["--all", "--delete", "-y", "-y"]) == exitUsage
    let st =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    check st.db.scalar(string, "select name from sector where id = :id", id = twice) ==
      "Mirador Alto"
    check countRetired(st, segmentKind) == 1 and countRetired(st, climbKind) == 0

  test "--auto forgets the name and names that one again (offline: it waits for the network)":
    let (s, twice, everyone) = world("segments-auto")
    let path = s.path
    s.close()
    check command.run(testGlobals(path), @["--names", "Mirador", "--auto"]) == exitOk
    let st =
      openSession(path, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    check st.db.scalar(
      int, "select count(*) from sector where id = :id and name is null", id = twice
    ) == 1
    check st.db.scalar(string, "select name from sector where id = :id", id = everyone) ==
      "Pocuro"
