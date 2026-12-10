import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[globals, keys, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/summary/[command, params]
from nimchoo/registry import allAccess, allFragments, extensions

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
  ## What `nch summary --full` prints.
  let c = choose(g, none(string)).params
  var picks: seq[Pick]
  s.reading:
    picks = c.pick(s)
  fullLines(s, c, picks, room(100)).mapIt(it.text)

suite "nch summary: the command line":
  test "a subject, and --full":
    check parseArgs(@[]).params.subject.isNone
    check parseArgs(@["activities", "--full"]).params ==
      Params(full: true, subject: some("activities"))
    check parseArgs(@["a", "b"]).problem != ""
  test "the subject must have sections":
    check choose(g, none(string)).params.subject.name == "activities"
    check choose(g, some("climbs")).problem == "there is no summary of climbs"
    check choose(g, some("nope")).problem.contains("nope")
  test "the sections are in the order the packages are built: the ride before its efforts":
    check choose(g, none(string)).params.sections.mapIt(it.name) ==
      @["ride", "efforts", "impulse", "zones"]

func goes(s: Step): int =
  ## where a step goes (-1: it quits)
  if s.kind == stGo: s.to else: -1

suite "nch summary: the keys":
  test "right, space and Enter the next, left the one before, stopping at the ends":
    for k in [Key(kind: kkRight), Key(kind: kkChar, c: ' '), Key(kind: kkChar, c: '\r')]:
      check stepOf(k, 0, 3).goes == 1
      check stepOf(k, 2, 3).goes == 2
    check stepOf(Key(kind: kkLeft), 2, 3).goes == 1
    check stepOf(Key(kind: kkLeft), 0, 3).goes == 0
  test "q, Ctrl-C, Ctrl-D and the end of the input quit; anything else stays":
    for k in [
      Key(kind: kkChar, c: 'q'),
      Key(kind: kkChar, c: '\x03'),
      Key(kind: kkChar, c: '\x04'),
      Key(kind: kkEnded),
    ]:
      check stepOf(k, 1, 3).kind == stQuit
    for k in [Key(kind: kkInterrupted), Key(kind: kkUp), Key(kind: kkChar, c: 'x')]:
      check stepOf(k, 1, 3).goes == 1

suite "nch summary: what is shown":
  test "each selected activity (the newest first), its title, then its sections in full":
    let s = world("full")
    defer:
      s.close()
    let lines = s.shown
    check lines.len == 7
    check lines[0].contains("short") and not lines[0].contains("km") and
      # (the title says which ride: when, not how far)
    lines[0].endsWith(" 1/2")
    check lines[1] == "" # (each section after a blank line, the first too)
    checkpoint "line 2: " & lines[2]
    check lines[2] == "ride 20.0km @ 1h00m,1h00m: 20.0kmh,20.0kmh"
    checkpoint "line 3: " & lines[3]
    check lines[3] == ""
    checkpoint "line 4: " & lines[4]
    check lines[4].contains("long")
    check lines[4].endsWith(" 2/2")
  test "the ride's tags on a line of their own, after the word":
    let s = world("tags")
    defer:
      s.close()
    s.db.execute(
      """insert into activity_tag(activity_id, tag, folded)
         select id, 'bike:cotic', 'bike:cotic' from activity"""
    )
    let lines = s.shown
    check lines[4] == "tags bike:cotic"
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
    check lines[0].contains("long") and lines[4].contains("short")
