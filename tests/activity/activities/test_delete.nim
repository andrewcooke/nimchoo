import std/[options, os, times, unittest]
import nimchoo/core/[globals, ids]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/remove
import nimchoo/pkg/spine/selection/selection
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/activities/deleterun
import nimchoo/pkg/activity/activities/command as activitiesCommand
import nimchoo/pkg/activity/tags/[step, tag]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[climbrows, styles, testglobals, userdata]

let dir = getTempDir() / "nch-test-delete"

proc fresh(name: string): string =
  removeDir(dir / name)
  createDir(dir / name)
  dir / name / "x.db"

proc runAs(db, user: string, args: varargs[string]): int =
  ## nch --user USER activities --delete ARGS
  activitiesCommand.run(testGlobals(db, user), @["--delete"] & @args)

proc run(db: string, args: varargs[string]): int =
  ## nch activities --delete ARGS
  runAs(db, "", @args)

proc selected(s: Session): seq[ActivityId] =
  ## The ids of the user's selection.
  selectedIds(s)

proc sportIs(s: Session, a: int64, sport: string) =
  ## Give the activity `a` its sport, as an import does (a tag).
  discard s.db.addTags(ActivityId(a), [sportTag(some(sport), none(string)).get])

proc tagFile(s: Session, name, tag: string) =
  ## Give the activities of the file `name` the tag.
  for a in s.db.query(
    int64,
    "select a.id from activity a join file f on f.id = a.file_id where f.name = :name",
    name = name,
  ):
    discard s.db.addTags(ActivityId(a), [parseTag(tag).tag.get])

proc sportOfFile(s: Session, name, sport: string) =
  ## Give the activities of the file `name` their sport, as an import does.
  s.tagFile(name, $sportTag(some(sport), none(string)).get)

proc extra(s: Session, tag: string, session, startT: int, sport = "") =
  ## A second activity (another session) in the file `tag`.
  let f = s.db.scalar(int64, "select id from file where name = :name", name = tag)
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, :session, :startT, :endT, :startT, :endT)",
    fileId = f,
    session = session,
    startT = startT,
    endT = startT + 10,
  )
  if sport.len > 0:
    s.sportIs(s.db.scalar(int64, "select max(id) from activity"), sport)
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, max(id), (select count(*) from activity_selection where user_id = :userId) from activity",
    userId = s.userId,
  )

proc fixedZone(westOfUtc: int): Timezone =
  ## A zone at a fixed offset (seconds west of UTC, as `std/times` counts).
  proc info(t: Time): ZonedTime =
    ZonedTime(time: t, utcOffset: westOfUtc, isDst: false)

  newTimezone("fixed", info, info)

suite "delete: the plan":
  test "the activities, their files, the sports and the dates":
    let d = fresh("plan")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    fill(s, "a")
    fill(s, "b")
    s.db.execute(
      "update activity_all set start_epoch = 1535371200 where file_id = (select id from file where name = 'a')"
    )
    s.db.execute(
      "update activity_all set start_epoch = 1535500000 where file_id = (select id from file where name = 'b')"
    )
    s.sportOfFile("a", "cycling")
    s.sportOfFile("b", "running")
    let p = planDelete(s, s.selected)
    check p.ids.len == 2 and p.fileIds.len == 2
    let sports = sportsOf(s, p.ids)
    check sports == @[("cycling", 1), ("running", 1)]
    check question(p, sports, utc()) ==
      "2 activities (cycling 1, running 1) from 2018-08-27 to 2018-08-28"
    check question(Plan(), @[], utc()) == "0 activities"
    # the days are those of the list of activities, in its zone: 2018-08-27 12:00 UTC is still the 27th at UTC-11 and
    # 2018-08-28 23:46 UTC is the 29th at UTC+3
    check question(p, sports, fixedZone(11 * 3600)) ==
      "2 activities (cycling 1, running 1) from 2018-08-27 to 2018-08-28"
    check question(p, sports, fixedZone(-3 * 3600)) ==
      "2 activities (cycling 1, running 1) from 2018-08-27 to 2018-08-29"
  test "the sports are counted by sport, whatever the sub-sport the tags say; the most first":
    let d = fresh("sports")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    for name in ["a", "b", "c"]:
      fill(s, name)
    s.tagFile("a", "sport:cycling:road")
    s.tagFile("b", "sport:cycling:gravel")
    s.tagFile("c", "sport:running")
    check sportsOf(s, planDelete(s, s.selected).ids) == @[
      ("cycling", 2), ("running", 1)
    ]
  test "only the user's own activities are planned, whatever ids are given":
    let d = fresh("planown")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    addUser(d, "bob")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    fill(s, "mine")
    let bob = openSession(
      d, allFragments, some("bob"), access = allAccess, extensions = extensions
    )
    defer:
      bob.close()
    fill(bob, "bobs")
    let p = planDelete(s, @[ActivityId(1), ActivityId(2)])
    check p.ids == @[ActivityId(1)]
  test "one activity, one day; no sport recorded":
    let d = fresh("one")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    fill(s, "a")
    s.db.execute("update activity_all set start_epoch = 1535371200")
    let p = planDelete(s, s.selected)
    check question(p, sportsOf(s, p.ids), utc()) == "1 activity (- 1) on 2018-08-27"

suite "delete: the command":
  test "without -y nothing is deleted; with -y the activities and what was made from them go, the climbs stay":
    let d = fresh("basic")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "a")
    fill(s, "b")
    s.db.execute("insert into segment(length_m, name) values (1000, 'Cerro')")
    s.db.climbOfLast(50.0, 5.0)
    s.db.execute(
      """insert into effort(segment_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
      select 1, id, 1, 61, 60, 0 from activity"""
    )
    s.db.execute("insert into climbs_done(activity_id) select id from activity")
    s.db.execute("insert into efforts_done(activity_id) select id from activity")
    s.close()
    check run(d, "--no") == exitFailure
    let before =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    check before.count("activity") == 2 and before.count("effort") == 2
    before.close()
    check run(d, "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    for t in [
      "activity", "series", "ride_break", "activity_selection", "effort",
      "efforts_done", "climbs_done", "file", "seen_file",
    ]:
      check after.count(t) == 0
    check after.count("segment") == 1 and
      after.db.scalar(string, "select name from segment") == "Cerro"
  test "only the selection is deleted":
    let d = fresh("only")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "a")
    fill(s, "b")
    s.db.execute(
      "delete from activity_selection where activity_id = (select a.id from activity a join file f on f.id = a.file_id where f.name = 'b')"
    )
    s.close()
    check run(d, "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 1 and
      after.db.scalar(string, "select name from file") == "b"
    check after.count("seen_file") == 1 and after.count("series") == 1
  test "only the user's own selection is looked at: --user":
    let d = fresh("user")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
      # (the database, so that a user can be added)
    addUser(d, "bob")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "mine")
    let bob = openSession(
      d, allFragments, some("bob"), access = allAccess, extensions = extensions
    )
    fill(bob, "bobs")
    bob.close()
    s.close()
    check runAs(d, "bob", "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 1 and
      after.db.scalar(string, "select name from file") == "mine"
  test "a file that holds other activities is kept until the last goes":
    let d = fresh("sessions")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "tri")
    s.extra("tri", 1, 100, "swimming")
    s.db.execute(
      "delete from activity_selection where activity_id = (select min(id) from activity)"
    ) # only the second is selected
    s.close()
    check run(d, "-y") == exitOk
    let mid = openSession(d, allFragments, access = allAccess, extensions = extensions)
    check mid.count("activity") == 1 and mid.count("file") == 1 and
      mid.count("seen_file") == 1 # (the file stays)
    mid.db.execute(
      "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
      userId = mid.userId,
    )
    mid.close()
    check run(d, "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 0 and after.count("file") == 0 and
      after.count("seen_file") == 0
  test "nothing selected: said, and not an error":
    let d = fresh("none")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "a")
    s.db.execute("delete from activity_selection")
    s.close()
    check run(d, "-y") == exitOk
    let again =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      again.close()
    check again.count("activity") == 1
  test "criteria pick the activities, with no need of a selection":
    let d = fresh("criteria")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "run")
    fill(s, "ride")
    fill(s, "ride2")
    # (the tags an import gives them)
    s.sportOfFile("run", "running")
    s.sportOfFile("ride", "cycling")
    s.sportOfFile("ride2", "cycling")
    s.db.execute("delete from activity_selection")
    s.close()
    check run(d, "--tags", "sport:cycling*", "--no") == exitFailure # no -y: nothing done
    let before =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    check before.count("activity") == 3
    before.close()
    check run(d, "--tags", "sport:cycling*", "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 1 and
      after.db.scalar(string, "select tag from activity_tag") == "sport:running"
  test "--all deletes every activity of the user, and not another user's":
    let d = fresh("all")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    addUser(d, "bob")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "a")
    fill(s, "b")
    let bob = openSession(
      d, allFragments, some("bob"), access = allAccess, extensions = extensions
    )
    fill(bob, "bobs")
    bob.close()
    s.db.execute("delete from activity_selection")
    s.close()
    check run(d, "--all", "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 1 and
      after.db.scalar(string, "select name from file") == "bobs"
    check after.count("user") == 2 # (the users stay)
  test "no activity meets the criteria: said, not an error":
    let d = fresh("nomatch")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    fill(s, "a")
    s.close()
    check run(d, "--tags", "sport:swimming*", "-y") == exitOk
      # (nobody has the tag: nothing found, said)
    check run(d, "--starts", "2030-01-01..", "-y") == exitOk
    let after =
      openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.count("activity") == 1
  test "bad arguments, and help":
    let d = fresh("args")
    check run(d, "--help") == exitOk
    check run(d, "--nonesuch") == exitUsage
    check run(d, "x") == exitUsage
    check activitiesCommand.run(testGlobals(d), @["--all", "--delete", "--select"]) ==
      exitUsage
    check activitiesCommand.run(testGlobals(d), @["--all", "--delete", "-v"]) ==
      exitUsage
    check not fileExists(d)

suite "delete: progress":
  test "the report comes after each chunk: how many activities are gone and how many files are forgotten":
    let d = fresh("progress")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    for i in 1 .. 60:
      fill(s, "t" & $i)
    var seen: seq[(int, int, int)]
    let done = deleteActivities(
      s,
      planDelete(s, s.selected),
      proc(n, total, files: int) {.closure, raises: [].} =
        seen.add (n, total, files)
      ,
    )
    check seen == @[(25, 60, 25), (50, 60, 50), (60, 60, 60)]
    check done == Done(activities: 60, files: 60, kept: 0)
    check s.count("activity") == 0 and s.count("file") == 0
  test "a file with activities in two chunks is forgotten when the later one goes; one that keeps an activity stays":
    let d = fresh("progressfiles")
    let s = openSession(d, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    fill(s, "tri") # activity 1, file tri
    for i in 1 .. 29:
      fill(s, "t" & $i) # activities 2 .. 30
    s.extra("tri", 1, 100, "swimming")
      # activity 31: a second session of tri, in the second chunk
    fill(s, "keeper") # activity 32: its file will keep another activity
    s.extra("keeper", 1, 200, "running") # activity 33
    s.db.execute("delete from activity_selection where activity_id = 33")
    var seen: seq[(int, int, int)]
    let done = deleteActivities(
      s,
      planDelete(s, s.selected),
      proc(n, total, files: int) {.closure, raises: [].} =
        seen.add (n, total, files)
      ,
    )
    check seen ==
      @[(25, 32, 24), (32, 32, 30)]
        # tri stays in the first chunk (its second session is to come)
    check done.activities == 32 and done.kept == 1 and done.files == 30
      # (tri and the 29 others; keeper stays)
    check s.count("activity") == 1 and
      s.db.scalar(string, "select name from file") == "keeper"

suite "delete: the display":
  test "two lines, as the import's: the word emphasised, then the counts bad joined by hidden dots":
    let lines = deletingLines(340, 1381, 120)
    check lines.len == 2
    check lines[0].text == "deleting 340 / 1,381 activities"
    check emphasised(lines[0][0]) and lines[0][0].text == "deleting "
    check lines[1].text == "activities 340 · files 120"
    check styleOf(lines[1][0]) == "bad" and styleOf(lines[1][2]) == "bad"
    check lines[1][1].text == " · " and styleOf(lines[1][1]) == "hide"
    check deletingLines(1, 1, 1)[0].text == "deleting 1 / 1 activity"
