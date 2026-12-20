import std/[algorithm, options, os, sequtils, strutils, times, unittest]
import nimchoo/core/[errors, extension, globals, ids, logfile, tabular]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/landmarks
import nimchoo/pkg/registry/subject/sort
import nimchoo/pkg/activity/activities/[criteria, sorting]
import nimchoo/pkg/activity/activities/command as listCommand
import nimchoo/pkg/activity/sectors/ordinal
import nimchoo/pkg/activity/tags/[step, tag]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, climbrows, rooms, styles, testglobals]

let values = activityValues(extensions.get(valuePoint)) ## (as the command has them)

func printed(l: Listing): seq[Line] =
  ## The listing as it is printed.
  l.notes & l.table.linesOf & (if l.last.isSome: @[l.last.get] else: @[])

func climbTimeNeeds(values: seq[Value]): seq[string] =
  ## What the activities' value `climb-time` reads, as the command finds it.
  tasksOf(values, @["climb-time"])
let dir = getTempDir() / "nch-test-select"

const
  july1 = 1530446400 # 2018-07-01T12:00Z
  aug15 = 1534334400 # 2018-08-15T12:00Z
  aug27 = 1535371200 # 2018-08-27T12:00Z

proc addActivity(
    s: Session,
    userId: UserId,
    tag: string,
    startT: int,
    wkt: string,
    sport = "",
    subSport = "",
    lon = 0.0,
    lat = 0.0,
) =
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
    userId = userId,
    name = tag,
    sha256 = tag,
  )
  let f = s.db.scalar(int64, "select max(id) from file")
  s.db.execute(
    """insert into activity_all(file_id, session, start_epoch, end_epoch,
                                       distance_m, riding_start_epoch, riding_end_epoch)
                  values (:fileId, 0, :startT, :endT, 12345.0, :startT, :endT)""",
    fileId = f,
    startT = startT,
    endT = startT + 3661, # (no breaks: 1h01m active)
  )
  let a = s.db.scalar(int64, "select max(id) from activity")
  let sportT = sportTag(
    if sport.len > 0:
      some(sport)
    else:
      none(string),
    if subSport.len > 0:
      some(subSport)
    else:
      none(string),
  ) # (as an import gives it)
  if sportT.isSome:
    discard s.db.addTags(ActivityId(a), [sportT.get])
  s.db.execute(
    "update activity_all set start_point = MakePoint(:lon, :lat, 4326) where id = :id",
    lon = lon,
    lat = lat,
    id = a,
  )
  s.db.execute(
    "insert into route(activity_id, geom) values (:activityId, GeomFromText(:wkt, 4326))",
    activityId = a,
    wkt = wkt,
  )

proc world(name: string, together = false): string =
  ## A database with users default and bob (`together`: every activity is the default user's); the activities (by tag):
  ## lisbon1 (default, July, cycling/road), paris (default, 27 Aug, the latest,
  ## running/trail), lisbon2 (bob, 15 Aug, cycling with no sub-sport).
  removeDir(dir / name)
  result = dir / name / "x.db"
  let s = openSession(result, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute("insert into user(name) values ('bob')")
  let bob = UserId(s.db.scalar(int64, "select id from user where name = 'bob'"))
  addActivity(
    s, s.userId, "lisbon1", july1, "MULTILINESTRING((-9.14 38.72, -9.10 38.75))",
    "cycling", "road", -9.14, 38.72,
  )
  addActivity(
    s, s.userId, "paris", aug27, "MULTILINESTRING((2.35 48.85, 2.40 48.90))", "running",
    "trail", 2.35, 48.85,
  )
  addActivity(
    s,
    (if together: s.userId else: bob),
    "lisbon2",
    aug15,
    "MULTILINESTRING((-9.20 38.70, -9.15 38.74))",
    "cycling",
    "",
    -9.20,
    38.70,
  )

proc tagged(db, name: string, tags: varargs[string]) =
  ## Give the activity of the file `name` these tags.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  let a = ActivityId(
    s.db.scalar(
      int64,
      "select a.id from activity a join file f on f.id = a.file_id where f.name = :name",
      name = name,
    )
  )
  var ts: seq[Tag]
  for t in tags:
    ts.add parseTag(t).tag.get
  discard s.db.addTags(a, ts)

proc list(db: string, args: varargs[string]): int =
  listCommand.run(testGlobals(db), @args)

proc save(db: string, args: varargs[string]): int =
  ## list, and keep the result as the selection
  list(db, @args & "--select")

proc chosen(db: string): seq[string] =
  ## The tags of the selected activities of the default user.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  result = s.db.query(
    string,
    """select f.name from activity_selection l join activity a
      on a.id = l.activity_id join file f on f.id = a.file_id where l.user_id = :userId""",
    userId = s.userId,
  )
  result.sort

suite "list: the command":
  test "no arguments shows the selection and changes nothing":
    let db = world("show")
    check list(db) == exitOk
    check chosen(db).len == 0
    discard save(db, "--all")
    check list(db) == exitOk
    check chosen(db) == @["lisbon1", "paris"]

  test "without --save nothing is stored":
    let db = world("nosave")
    check list(db, "--all") == exitOk # (everything of the user's, listed)
    check list(db, "--first", "1") == exitOk
    check chosen(db).len == 0
    discard save(db, "--first", "1")
    check chosen(db) == @["paris"]
    check list(db, "--last", "1") == exitOk # listing again does not change it
    check chosen(db) == @["paris"]

  test "--gps and --no-gps: with and without positions":
    let db = world("gps")
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.putTrack(
      s.db.scalar(
        int64,
        "select a.id from activity a join file f on f.id = a.file_id where f.name = 'lisbon1'",
      ),
      @[Coord(t: UnixTime(1), lon: 1.0, lat: 2.0)],
    )
    s.close()
    discard save(db, "--gps")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--no-gps")
    check chosen(db) == @["paris"]
    discard save(db, "--no-gps", "--tags", "sport:cycling*") # (with the other criteria)
    check chosen(db).len == 0
    check list(db, "--gps", "--no-gps") == exitUsage
    check list(db, "--no-gps", "--gps") == exitUsage

  test "--select needs criteria or --all; --all does not go with criteria (but with the limits)":
    let db = world("selectneeds")
    discard save(db, "--all")
    check list(db, "--select") == exitUsage
    check list(db, "--all", "--tags", "sport:cycling*") == exitUsage
    check list(db, "--all", "--first", "1") == exitOk
    check chosen(db) == @["lisbon1", "paris"]

  test "saving a list with nothing in it empties the selection":
    let db = world("saveempty")
    discard save(db, "--all")
    check save(db, "--starts", "2030-01-01..") == exitOk
    check chosen(db).len == 0

  test "only the current user's activities: --user says whose":
    let db = world("users")
    check save(db, "--all") == exitOk
    check chosen(db) == @["lisbon1", "paris"] # (not bob's lisbon2)
    check listCommand.run(testGlobals(db, user = "bob"), @["--all", "--select"]) ==
      exitOk
    let b = openSession(
      db, allFragments, some("bob"), access = allAccess, extensions = extensions
    )
    defer:
      b.close()
    check b.db.scalar(
      int,
      "select count(*) from activity_selection where user_id = (select id from user where name = 'bob')",
    ) == 1

  test "each run replaces the selection":
    let db = world("replace")
    discard save(db, "--all")
    check chosen(db).len == 2
    discard save(db, "--first", "1")
    check chosen(db) == @["paris"]
    discard save(db, "--starts", "..2018-07-31")
    check chosen(db) == @["lisbon1"]

  test "--also adds the selection to what is found; with --select it is added to the selection":
    let db = world("also", true)
    discard save(db, "--tags", "sport:running*")
    check chosen(db) == @["paris"]
    check list(db, "--tags", "sport:*:road", "--also") == exitOk # (shown, not kept)
    check chosen(db) == @["paris"]
    check list(db, "--tags", "sport:*:road", "--also", "--select") == exitOk
    check chosen(db) == @["lisbon1", "paris"]
    check list(db, "--tags", "sport:*:road", "--also", "--select") == exitOk
      # (one already in it stays once)
    check chosen(db) == @["lisbon1", "paris"]

  test "--within searches only the selection; with --select it narrows the selection":
    let db = world("within", true)
    discard save(db, "--tags", "sport:cycling*")
    check chosen(db) == @["lisbon1", "lisbon2"]
    check list(db, "--within", "--tags", "sport:running*") == exitOk
      # (finds none, keeps nothing)
    check chosen(db) == @["lisbon1", "lisbon2"]
    check list(db, "--within", "--tags", "sport:*:road", "--select") == exitOk
    check chosen(db) == @["lisbon1"]

  test "--within: `latest` is the latest activity of the selection":
    let db = world("withinlatest", true)
    discard save(db, "--tags", "sport:cycling*")
    # the latest of all is paris; of the selection, lisbon2 (in Lisbon)
    check list(db, "--within", "--from", "latest", "--radius", "50km", "--select") ==
      exitOk
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--from", "latest", "--radius", "50km")
    check chosen(db) == @["paris"]

  test "--also and --within go only where they mean something":
    let db = world("refused", true)
    check list(db, "--within") == exitUsage # (alone it would only show the selection)
    check list(db, "--also") == exitUsage
    check list(db, "--within", "--all") == exitUsage
    check list(db, "--within", "--also", "--names", "x") == exitUsage
    check list(db, "--delete", "--also", "--names", "x") == exitUsage

  test "the first or last few, of those that meet the other criteria":
    let db = world("few", true)
    discard save(db, "--first", "2")
    check chosen(db) == @["lisbon2", "paris"] # (of all three, by start time)
    discard save(db, "--last", "1")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--starts", "2018-08-01..", "--last", "1")
    check chosen(db) == @["lisbon2"] # (of bob's and paris: only after 1 Aug)
    discard save(db, "--starts", "2018-08-01..", "--first", "5")
    check chosen(db) == @["lisbon2", "paris"]

  test "by the sport's tag (as an import gives it); several patterns mean all of them":
    let db = world("sport", true)
    discard save(db, "--tags", "sport:cycling*")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--tags", "SPORT:running*") # (case does not matter)
    check chosen(db) == @["paris"]
    discard save(db, "--tags", "sport:*")
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]
    discard
      save(db, "--tags", "sport:running*", "sport:cycling*") # ("and": none has both)
    check chosen(db).len == 0

  test "--tags has a column of the tags that matched any pattern, and no others":
    let db = world("tagcolumn", true)
    tagged(db, "lisbon1", "bike:Cotic", "place:lisbon")
    tagged(db, "paris", "bike:bowman")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    proc shown(args: varargs[string]): seq[string] =
      listActivities(
        st, parseArgs(@args, utc(), values = values).params, utc(), dwColour
      ).printed.texts

    let bikes = shown("--tags", "BIKE:*") # (matched as the filter matches: folded)
    check bikes[0].endsWith("from  tags")
    check bikes[1].endsWith("bike:bowman") # (paris, the newest)
    check bikes[2].endsWith("bike:Cotic") # (as given)
    check bikes.len == 4 # (and the last line: lisbon2 has no bike)
    let two = shown("--tags", "bike:*", "sport:*road")
    check two[1].endsWith("bike:Cotic sport:cycling:road")
      # (in the order of their folded forms)
  test "by the sub-sport, in the same tag; no sub-sport, the sport alone":
    let db = world("subsport", true)
    discard save(db, "--tags", "sport:*:road")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--tags", "sport:cycling") # (exactly: lisbon2 has no sub-sport)
    check chosen(db) == @["lisbon2"]
    discard save(db, "--tags", "sport:*:trail")
    check chosen(db) == @["paris"]

  test "sport combined with the other criteria, and before --first":
    let db = world("sportand", true)
    discard save(db, "--tags", "sport:cycling*", "--first", "1")
    check chosen(db) == @["lisbon2"] # (the newest cycling, not the newest)
    discard save(db, "--tags", "sport:cycling*", "--tags", "sport:*:road")
    check chosen(db) == @["lisbon1"]
    discard save(
      db, "--tags", "sport:cycling*", "--from", "38.73,-9.13", "--starts",
      "..2018-08-01",
    )
    check chosen(db) == @["lisbon1"]

  test "a tag nobody has finds nothing, which is no failure":
    let db = world("nosport", true)
    check list(db, "--tags", "sport:swimming*") == exitOk
    check list(db, "--tags", "sport:cycling*", "swimming") == exitOk

  proc setNumbers(db, tag: string, distanceM, activeS: string) =
    ## Give the activity of the file `tag` its distance (NULL: "null") and active time (its riding, with no breaks).
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    st.db.execute(
      (
        "update activity_all set distance_m = " & distanceM &
        ", riding_end_epoch = riding_start_epoch + " & activeS &
        " where file_id = (select id from file where name = '" & tag & "')"
      )
    )

  test "by distance, inclusive, and not recorded is never in":
    let db = world("distance", true)
    setNumbers(db, "lisbon1", "10000", "3600")
    setNumbers(db, "paris", "30000", "7200")
    setNumbers(db, "lisbon2", "null", "0")
    discard save(db, "--distance", "20km..")
    check chosen(db) == @["paris"]
    discard save(db, "--distance", "..10km")
    check chosen(db) == @["lisbon1"] # (10 km counts; the unrecorded does not)
    discard save(db, "--distance", "10km..30km")
    check chosen(db) == @["lisbon1", "paris"]
    discard save(db, "--distance", "10.001km..29.999km")
    check chosen(db).len == 0
    discard save(db, "--distance", "1m..")
    check chosen(db) == @["lisbon1", "paris"] # (bob's has no distance at all)

  test "by active time":
    let db = world("active", true)
    setNumbers(db, "lisbon1", "10000", "3600")
    setNumbers(db, "paris", "30000", "7200")
    setNumbers(db, "lisbon2", "50000", "10800")
    discard save(db, "--active", "2h..")
    check chosen(db) == @["lisbon2", "paris"]
    discard save(db, "--active", "..1h")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--active", "1h01m..2h59m")
    check chosen(db) == @["paris"]

  test "ranges come before --first, and combine with the other criteria":
    let db = world("rangeand", true)
    setNumbers(db, "lisbon1", "10000", "3600")
    setNumbers(db, "paris", "30000", "7200")
    setNumbers(db, "lisbon2", "50000", "10800")
    discard save(db, "--distance", "40km..", "-n", "1")
    check chosen(db) == @["lisbon2"]
    discard
      save(db, "--distance", "5km..", "--tags", "sport:cycling*", "--active", "..1h30m")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--distance", "5km..", "-n", "2")
    check chosen(db) == @["lisbon2", "paris"]

  proc numbered(name: string): string =
    ## the world (together), with lisbon1 10 km / 1 h, paris 30 km / 2 h, lisbon2 50 km / 3 h
    result = world(name, true)
    setNumbers(result, "lisbon1", "10000", "3600")
    setNumbers(result, "paris", "30000", "7200")
    setNumbers(result, "lisbon2", "50000", "10800")

  test "latest is the newest of those that meet the other criteria":
    let db = numbered("latest1")
    # overall the newest is paris (running, 30 km); among the cycling ones it is lisbon2 (bob's)
    discard save(db, "--distance", "latest~1km")
    check chosen(db) == @["paris"]
    discard save(db, "--tags", "sport:cycling*", "--from", "latest", "--radius", "1km")
    check chosen(db) == @["lisbon2"] # (lisbon1 starts 6 km away)
    discard save(db, "--tags", "sport:cycling*", "--distance", "latest~20%")
    check chosen(db) == @["lisbon2"] # 40-60 km
    discard save(db, "--tags", "sport:cycling*", "--distance", "latest~90%")
    check chosen(db) == @["lisbon1", "lisbon2"] # 5-95 km
    discard save(db, "--distance", "latest~5km")
    check chosen(db) == @["paris"] # the latest is paris: 25-35 km
    discard save(db, "--active", "latest~1h30m")
    check chosen(db) == @["lisbon1", "lisbon2", "paris"] # 30m-3h30m

  test "rides like the latest: distance and time together":
    let db = numbered("latest2")
    discard save(db, "--distance", "latest~10%", "--active", "latest~10%")
    check chosen(db) == @["paris"]
    discard save(db, "--starts", "2018-08-01..2018-08-20", "--distance", "latest~10%")
    check chosen(db) == @["lisbon2"] # the latest in that month is bob's

  test "--from latest respects the other criteria":
    let db = numbered("latest3")
    discard save(db, "--tags", "sport:cycling*", "--from", "latest", "--radius", "5km")
    check chosen(db) ==
      @["lisbon2"] # (the latest cycling ride, not the latest ride; 5 km round it)
    discard save(db, "--radius", "5km") # alone: --from latest, of everything: paris
    check chosen(db) == @["paris"]

  test "previous is the one activity that was selected before":
    let db = numbered("previous1")
    discard save(db, "--tags", "sport:cycling") # the one ride: lisbon2 (bob's)
    check chosen(db) == @["lisbon2"]
    discard save(db, "--from", "previous", "--radius", "10km")
    check chosen(db) == @["lisbon1", "lisbon2"] # those that start near where it started
    discard save(db, "--tags", "sport:cycling")
    discard save(db, "--distance", "previous~20%")
    check chosen(db) == @["lisbon2"] # 40-60 km: itself
    discard save(db, "--tags", "sport:cycling")
    discard save(db, "--distance", "previous~90%", "--active", "previous~1h")
    check chosen(db) ==
      @["lisbon2", "paris"]
        # 5-95 km, and 3h +- 1h = 2h-4h, inclusive: paris at 2h is in, lisbon1 at 1h is out

  test "previous is read before the selection is replaced":
    let db = numbered("previous2")
    discard save(db, "--tags", "sport:cycling")
    check save(
      db, "--from", "previous", "--radius", "10km", "--distance", "previous~90%"
    ) == exitOk
    check chosen(db) == @["lisbon1", "lisbon2"] # now two are selected
    check save(db, "--names", "previous") == exitFailure # so it cannot be run again
    check chosen(db) == @["lisbon1", "lisbon2"] # and nothing changed

  test "previous needs exactly one selected":
    let db = numbered("previous3")
    check list(db, "--names", "previous") == exitFailure # none
    discard save(db, "--all")
    check list(db, "--distance", "previous~10%") == exitFailure # three
    check list(db, "--from", "previous") == exitFailure
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]

  test "--from previous":
    let db = numbered("previous4")
    discard save(db, "--tags", "sport:cycling*", "--last", "1") # the one ride: lisbon1
    discard save(db, "--from", "previous", "--radius", "5km")
    check chosen(db) == @["lisbon1"] # (lisbon2 started 6.9 km away)
    discard save(db, "--tags", "sport:cycling*", "--last", "1")
    discard save(db, "--from", "previous", "--radius", "10km")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--tags", "sport:running*") # paris
    check chosen(db) == @["paris"]
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    st.db.execute(
      "update activity_all set start_point = null where file_id = (select id from file where name = 'lisbon2')"
    )
    st.close()
    discard save(db, "--tags", "sport:cycling") # lisbon2, which has no start
    check save(db, "--from", "previous") == exitFailure
    check chosen(db) == @["lisbon2"]

  test "previous with latest: previous first, then latest among what is left":
    let db = numbered("previous5")
    discard save(db, "--tags", "sport:cycling*", "--last", "1")
      # the one ride: lisbon1 (cycling)
    # rides starting near it: the newest is lisbon2 (50 km); within 20% of that: 40-60
    discard
      save(db, "--from", "previous", "--radius", "10km", "--distance", "latest~20%")
    check chosen(db) == @["lisbon2"]

  test "a reference that has no recorded numbers":
    let db = numbered("previous6")
    setNumbers(db, "lisbon2", "null", "0")
    discard save(db, "--tags", "sport:cycling")
    check save(db, "--distance", "previous~10%") == exitFailure
      # (an active time is always known: worked out from the riding)
    check save(db, "--from", "previous", "--radius", "10km") == exitOk
      # its start is known
    check chosen(db) == @["lisbon1", "lisbon2"]

  test "the line says which one it used":
    let db = numbered("previous7")
    discard save(db, "--first", "1")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let r = listActivities(
      st,
      parseArgs(@["--names", "previous"], utc(), values = values).params,
      utc(),
      dwColour,
    ).printed
    check r.texts[0].startsWith("previous: 2018-08-27 12:00-") and
      r.texts[0].contains(" (running)")
  test "--near takes part in finding latest, as every criterion that does not use it":
    let db = world("nearlatest", true)
    # near Lisbon the latest is lisbon2 (no sub-sport: sport:cycling); of all, paris (running)
    discard
      save(db, "--near", "38.72,-9.14", "--radius", "20km", "--distance", "latest~1km")
    check chosen(db) == @["lisbon1", "lisbon2"]

  test "--first is not part of finding latest":
    let db = numbered("latest4")
    discard save(db, "-n", "1", "--distance", "latest~10%")
    check chosen(db) == @["paris"] # latest is paris, whatever -n picks

  test "when latest cannot be found, it says so and changes nothing":
    let db = numbered("latest5")
    discard save(db, "--all")
    check save(
      db, "--tags", "sport:cycling*", "--starts", "2030-01-01..", "--distance",
      "latest~5km",
    ) == exitFailure
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]
    setNumbers(db, "paris", "null", "0")
    check save(db, "--distance", "latest~5km") == exitFailure
      # paris is the latest and has no distance
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]
    check save(db, "--tags", "sport:swimming*", "--distance", "latest~1km") ==
      exitFailure # nobody has it: there is no latest

  test "bad ranges are a usage error and change nothing":
    let db = world("badrange")
    discard save(db, "--all")
    check list(db, "--distance", "5mi") == exitUsage
    check list(db, "--active", "90x..") == exitUsage
    check save(db, "--distance", "50..10km") == exitUsage
    check chosen(db) == @["lisbon1", "paris"]

  test "dates":
    let db = world("dates", true)
    discard save(db, "--starts", "2018-08-01..")
    check chosen(db) == @["lisbon2", "paris"]
    discard save(db, "--starts", "2018-08-01..2018-08-20")
    check chosen(db) == @["lisbon2"]
    discard save(db, "--starts", "2030-01-01..")
    check chosen(db).len == 0

  test "--from a place by its name: a landmark, or a place the names were loaded for; one that is not there is an error":
    let db = world("nearplace", true)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    addLandmark(s, @[], "Alfama", -9.13, 38.73, 500.0)
    s.close()
    discard save(db, "--from", "alfama", "--radius", "5km")
    check chosen(db) == @["lisbon1"] # (as --from 38.73,-9.13 --radius 5)
    check list(db, "--from", "nowhere") == exitFailure
    check list(db, "--from", "38.7") == exitUsage
      # (a number is a position written wrongly)

  test "a place's name means the first of the places it may mean near which the search finds something":
    let db = world("placechoice", true)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("insert into country(iso, name, geoname_id) values ('XX', 'X', 1)")
    for (id, name, pop, lon, lat) in [
      (1, "Gare", 9000, 2.35, 48.85), # where paris starts, the biggest
      (2, "Gare", 10, -9.14, 38.72), # where lisbon1 starts
      (3, "Alfama", 0, 10.0, 50.0), # nowhere near a ride
      (4, "Rua de Alfama", 0, -9.14, 38.72), # where lisbon1 starts: a word of its name
    ]:
      s.db.execute(
        "insert into feature(id, country, name, class, code, population, geom) values (:id, 'XX', :name, 'P', 'PPL', :pop, MakePoint(cast(:lon as real), cast(:lat as real), 4326))",
        id = id,
        name = name,
        pop = pop,
        lon = lon,
        lat = lat,
      )
    s.close()
    discard save(db, "--from", "gare", "--radius", "5km")
    check chosen(db) == @["paris"] # (the biggest, and the search finds paris there)
    discard save(db, "--from", "gare", "--radius", "5km", "--tags", "sport:cycling*")
    check chosen(db) == @["lisbon1"] # (no cycling near the biggest: the next)
    discard save(db, "--from", "gare", "--radius", "5km", "--within")
    check chosen(db) == @["lisbon1"] # (only the selection, lisbon1, is searched)
    discard save(db, "--from", "alfama", "--radius", "5km")
    check chosen(db) ==
      @["lisbon1"] # (the whole name finds nothing; a word of a name does)
    discard save(db, "--from", "alfama", "--radius", "5km", "--starts", "2030-01-01..")
    check chosen(db).len == 0 # (nothing anywhere: the first, and nothing found)

  test "--near: the route passes within 1 km unless told, wherever the ride started":
    let db = world("passing", true)
    # (lisbon1 goes from 38.72,-9.14 to 38.75,-9.10, about 5 km; lisbon2's route is 4 km from that end)
    discard save(db, "--near", "38.75,-9.10")
    check chosen(db) == @["lisbon1"]
    check save(db, "--from", "38.75,-9.10", "--radius", "1km") == exitOk
    check chosen(db).len == 0 # (it did not start there)
    discard save(db, "--near", "38.75,-9.10", "--radius", "5km")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard
      save(db, "--from", "38.72,-9.14", "--near", "38.75,-9.10", "--radius", "1km")
    check chosen(db) == @["lisbon1"] # (both: started there, and passed there)

  test "--from a point, 10 km unless told":
    let db = world("near", true)
    discard save(db, "--from", "38.73,-9.13")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--from", "38.73,-9.13", "--radius", "10km")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--from", "38.73,-9.13", "--radius", "5km")
    check chosen(db) == @["lisbon1"] # (it started 1.4 km away; the other 6.9 km)
    discard save(db, "--from", "38.73,-9.13", "--radius", "0.3km")
    check chosen(db).len == 0 # (nothing started within 300 m)
    discard save(db, "--from", "38.73,-9.13", "--radius", "5000km")
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]

  test "near across the date line":
    let db = world("dateline")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    addActivity(
      st,
      st.userId,
      "fiji",
      aug27 + 100,
      "MULTILINESTRING((179.95 -17.0, 179.96 -17.0))",
      "cycling",
      "road",
      179.95,
      -17.0,
    )
    addActivity(
      st,
      st.userId,
      "samoa",
      aug27 + 200,
      "MULTILINESTRING((-172.0 -13.8, -171.9 -13.8))",
      "cycling",
      "road",
      -172.0,
      -13.8,
    )
    st.close()
    discard save(db, "--from", "-17.0,-179.9", "--radius", "50km")
      # from the west side of the line
    check chosen(db) == @["fiji"]
    discard
      save(db, "--from", "-17.0,179.99", "--radius", "50km") # and from the east side
    check chosen(db) == @["fiji"]
    discard save(db, "--from", "-13.8,-172.0", "--radius", "5km")
    check chosen(db) == @["samoa"]
    discard save(db, "--from", "-17.0,179.9", "--radius", "1km") # not near enough
    check chosen(db).len == 0

  test "a radius on its own is around the latest activity":
    let db = world("radius", true)
    discard save(db, "--radius", "50km")
    check chosen(db) == @["paris"]

  test "near the latest activity":
    let db = world("latest", true)
    discard save(db, "--from", "latest", "--radius", "50km")
    check chosen(db) == @["paris"] # (the latest is in Paris)
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    st.db.execute(
      "update activity_all set start_point = null where file_id = (select id from file where name = 'lisbon2')"
    )
    st.close()
    check save(db, "--tags", "sport:cycling", "--from", "latest") == exitFailure
      # (bob's has no start
    check chosen(db) ==
      @["paris"]
        # to measure from;
        # nothing changed)

  test "criteria are combined":
    let db = world("and", true)
    discard save(db, "--from", "38.73,-9.13", "--first", "1")
    check chosen(db) == @["lisbon2"] # (the newest of those near Lisbon, not of all)
    discard save(db, "--from", "38.73,-9.13", "--starts", "..2018-08-01")
    check chosen(db) == @["lisbon1"]

  test "a bad request changes nothing":
    let db = world("bad", true)
    discard save(db, "--all")
    check save(db, "--first", "0") == exitUsage
    check save(db, "--starts", "soon") == exitUsage
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]

  test "deleting an activity's file takes it out of the selection":
    let db = world("cascade", true)
    discard save(db, "--all")
    check chosen(db).len == 3
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from file where name = 'lisbon2'")
    s.close()
    check chosen(db) == @["lisbon1", "paris"]

suite "list: what is shown":
  proc shown(
      db: string, args: varargs[string]
  ): tuple[lines: seq[Line], saved: Option[int]] =
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let p = parseArgs(@args, utc(), values = values)
    doAssert p.problem == "", p.problem
    let l = listActivities(st, p.params, utc(), dwColour)
    (l.printed, l.saved)

  test "--starts reads times on the computer's clock (a time of day on any day), and warns when the zones the rides were in would choose others":
    let db = world("zones")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    st.db.execute(
      "update activity_all set file_offset_s = 3600 where file_id in (select id from file where name = 'lisbon1')"
    )
    st.close()
    func warned(r: tuple[lines: seq[Line], saved: Option[int]]): seq[string] =
      r.lines.texts.filterIt("clock" in it)
    let noon = shown(db, "--starts", "12:00")
    check noon.lines.texts[^1].startsWith("done: 2 of 2 activities")
    check noon.warned ==
      @[
        "--starts reads times on this computer's clock: on the clocks of the zones they were ridden in, 1 activity would be chosen differently"
      ]
    check shown(db, "--starts", "13:00").warned.len == 1 # (none found; lisbon1 would be)
    check shown(db, "--starts", "2018").warned.len == 0
    check shown(db, "--starts", "11:00..").warned.len == 0 # (12:00 and 13:00 alike)
    check shown(db, "--tags", "sport:running", "--starts", "12:00").warned.len == 0
      # (only those the other criteria find)
    let again =
      openSession(db, allFragments, access = allAccess, extensions = extensions)
    again.db.execute(
      "update activity_all set zone_offset_s = 0 where file_id in (select id from file where name = 'lisbon1')"
    )
    again.close()
    check shown(db, "--starts", "12:00").warned.len == 0
      # (the zone of the places near the start is used before the file's)

  test "a table of the activities, the newest first, with a last line":
    let db = world("shown")
    let r = shown(db, "--all")
    check r.saved.isNone
    check r.lines.texts[0] == "start             sport    distance  active  from"
    check r.lines.texts[1] == "2018-08-27 12:00  running    12.3km   1h01m"
    check r.lines.texts[2] == "2018-07-01 12:00  cycling    12.3km   1h01m"
    check r.lines.texts[^1] ==
      "done: 2 of 2 activities; 24.7km, 2h02m (1 cycling, 1 running)"

  test "a value used to filter or sort is a column, with its total; one not used is not":
    let db = world("columns")
    check "elapsed" notin shown(db, "--all").lines.texts[0]
    let sorted = shown(db, "--all", "--sort", "elapsed").lines.texts
    check sorted[0] == "start             sport    distance  active  elapsed  from"
    check sorted[2] == "2018-07-01 12:00  cycling    12.3km   1h01m    1h01m"
    check sorted[^1] ==
      "done: 2 of 2 activities; 24.7km, 2h02m, elapsed 2h02m (1 cycling, 1 running)"
    check shown(db, "--elapsed", "1h..").lines.texts[0] == sorted[0]

  test "any value can be measured against latest or previous":
    let db = world("values-latest")
    let r = shown(db, "--elapsed", "latest~1%").lines.texts
    check r[0].startsWith("latest: 2018-08-27") and r[^1].startsWith("done: 2 of 2")

  test "the select style marks what is in the selection after the command, whatever is listed":
    let db = world("yellow")
    proc blueRows(lines: seq[Line]): seq[bool] =
      for l in lines:
        if l.text.startsWith("20"):
          # the rows (they start with a date)
          result.add l.anyIt(styleOf(it) == "select")

    check shown(db, "--all").lines.blueRows == @[false, false] # nothing selected yet
    discard save(db, "--tags", "sport:cycling*") # the selection: the cycling one
    check shown(db, "--all").lines.blueRows == @[false, true]
    check shown(db, "--tags", "sport:running*").lines.blueRows == @[false]
    check shown(db, "--tags", "sport:cycling*").lines.blueRows ==
      @[true] # (it is selected)
    check "match selected" notin shown(db, "--tags", "sport:cycling*").lines.texts[^1]
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let p = parseArgs(@[], utc(), values = values)
    check showSelection(st, false, none(Sorting), utc(), dwColour).printed.blueRows ==
      @[true] # the selection: all are
    check shown(db, "--all", "--select").lines.blueRows ==
      @[true, true] # --select: what is listed is the selection
    check shown(db, "--tags", "sport:running*").lines.blueRows ==
      @[true] # (selected now, by the --select above)
    check shown(db, "--tags", "sport:running*", "--also").lines.blueRows == @[
      true, true
    ]

  test "--tags: activities with a tag matching each pattern; -v shows them, in tag, the selection's colour round them":
    let db = world("tags", true)
    tagged(db, "lisbon1", "bike:Cotic", "Arrayán")
    tagged(db, "lisbon2", "bike:brompton")
    discard save(db, "--tags", "bike:*")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--tags", "BIKE:cotic", "arrayan")
      # (case and accents do not matter; "and")
    check chosen(db) == @["lisbon1"]
    check list(db, "--tags", "-x") == exitUsage
    let r = shown(db, "--all", "-v")
    check r.lines.texts[0].contains("  tags  ")
    let row = r.lines.filterIt(it.text.contains("Arrayán bike:Cotic"))
    check row.len == 1
    let t = row[0].unshaded.filterIt(it.text == "bike:Cotic")
    check t.len == 1 and
      t[0].styles ==
      @[styleName"select", styleName"tag"]
        # (lisbon1 is selected: the tag is drawn over the selection's band)

  test "-v adds the path of the file, -n is --first":
    let db = world("shownfile")
    let r = shown(db, "-v", "-n", "1")
    check r.lines.texts[0].endsWith("path")
    check r.lines.texts[1].endsWith("paris")

  test "saving: the count is in the select style (what is listed is now the selection), and the selection shows it":
    let db = world("shownsave")
    let r = shown(db, "--first", "1", "--select")
    check r.saved == some(1)
    check r.lines.texts[^1].startsWith("done: 1 of ")
    check "selected" notin r.lines.texts[^1] and "saved" notin r.lines.texts[^1]
    check r.lines[^1].anyIt(styleOf(it) == "select" and it.text == "1")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let again = showSelection(st, false, none(Sorting), utc(), dwColour).printed
    check again.texts[1].startsWith("2018-08-27 12:00  running")
    check again.texts[^1].startsWith("done: 1 of 2 activities;") and
      "match selected" notin again.texts[^1] # (no "of": nothing was chosen from)

  test "--sort: the first of the order is at the top; --select keeps the order with the selection":
    let db = world("sorted", true)
    block:
      let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
      defer:
        s.close()
      s.db.execute("update activity_all set distance_m = 1000.0 * id")
        # lisbon1 1km (July), paris 2km (27 Aug), lisbon2 3km (15 Aug)
    tagged(db, "lisbon1", "bike:Zed")
    tagged(db, "lisbon2", "bike:alpha")
    proc days(r: tuple[lines: seq[Line], saved: Option[int]]): seq[string] =
      for l in r.lines:
        if l.text.startsWith("20"):
          result.add l.text[5 .. 9]

    check shown(db, "--all").days == @["08-27", "08-15", "07-01"] # the newest first
    check shown(db, "--all", "--sort", "distance").days == @["08-15", "08-27", "07-01"]
    check shown(db, "--all", "--sort", "tag:BIKE").days ==
      @["08-15", "07-01", "08-27"] # (alpha, then Zed, then paris, which has no bike)
    check shown(db, "--all", "--sort", "tag:sport", "distance").days ==
      @["08-15", "07-01", "08-27"] # (cycling, cycling:road, running:trail)
    discard shown(db, "--all", "--sort", "distance", "--select")
    check shown(db).days == @["08-15", "08-27", "07-01"] # the selection, in its order
    check shown(db, "--sort", "start").days == @["08-27", "08-15", "07-01"]
    check shown(db).days == @["08-15", "08-27", "07-01"] # (not kept without --select)
    discard shown(db, "--sort", "start", "--select")
    check shown(db).days == @["08-27", "08-15", "07-01"] # (the same activities, kept so)
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]
    discard shown(db, "--all", "--sort", "distance", "--select")
    discard shown(db, "--all", "--select")
    check shown(db).days ==
      @["08-27", "08-15", "07-01"] # (--select without --sort: the default order)

  test "--first and --last are the ends of the order: of --sort, else the newest first":
    let db = world("sortedends", true)
    block:
      let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
      defer:
        s.close()
      s.db.execute("update activity_all set distance_m = 1000.0 * id")
        # lisbon1 1km (July), paris 2km (27 Aug), lisbon2 3km (15 Aug)
    discard save(db, "--first", "1")
    check chosen(db) == @["paris"]
    discard save(db, "--last", "1")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--all", "--sort", "distance", "--first", "2")
    check chosen(db) == @["lisbon2", "paris"]
    discard save(db, "--all", "--sort", "distance", "--last", "1")
    check chosen(db) == @["lisbon1"]
    tagged(db, "lisbon2", "bike:alpha")
    discard save(db, "--all", "--sort", "tag:bike", "--last", "2")
    check chosen(db) == @["lisbon1", "paris"] # (those with no bike: last)

  test "--sort: a key that is none is a usage error":
    for args in [@["--sort", "colour"], @["--sort", "tag"], @["--sort"]]:
      check parseArgs(args, utc(), values = values).problem.len > 0
    check "'colour' is not a key to sort by" in
      parseArgs(@["--sort", "colour"], utc(), values = values).problem

  test "an empty selection, and a list with nothing in it":
    let db = world("shownempty")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    check showSelection(st, false, none(Sorting), utc(), dwColour).printed.texts[0].startsWith(
      "nothing is selected"
    )
    check shown(db, "--starts", "2030-01-01..").lines.texts ==
      @["done: 0 of 2 activities"]

  test "--from and --near say where":
    let db = world("shownnear", true)
    let r = shown(db, "--from", "38.73,-9.13", "--radius", "10km")
    check r.lines.texts[0] == "starting near 38.7300,-9.1300, within 10km"
    check r.lines.texts[^1].startsWith("done: 2 of 3 activities")
    let p = shown(db, "--near", "38.75,-9.10")
    check p.lines.texts[0] == "passing near 38.7500,-9.1000, within 1km"

  test "-v says where it started and what it is called: the stored text":
    let db = world("verbose-place")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    st.db.execute(
      """update activity_all set start_place = 'Lisbon', name = 'Sintra and back'
      where file_id in (select id from file where name = 'lisbon1')"""
    )
    st.close()
    let rows = shown(db, "-v", "--all").lines.texts
    check rows[0].contains("  from")
    check rows[2].contains("Lisbon") and rows[2].contains("Sintra and back")
    check not rows[1].contains("Lisbon") and not rows[1].contains("Sintra")
      # paris: nothing stored
    check not shown(db, "--all").lines.texts[0].contains("path")
      # (the path only with -v)
    check shown(db, "--all").lines.texts[2].endsWith("Lisbon / Sintra and back")
      # (the place and name in every listing)

  test "-v says no GPS where the place and name would be, for an activity with no start; the sub-sport follows the sport":
    let db = world("verbose-noplace")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    st.db.execute(
      "update activity_all set start_point = null where file_id in (select id from file where name = 'paris')"
    )
    st.close()
    let rows = shown(db, "-v", "--all").lines.texts
    check rows[0].contains("  from") and rows[0].endsWith("path")
    check rows[2].contains("cycling/road") and not rows[2].contains("no GPS")
      # lisbon1: a start, though no place is stored
    check rows[1].contains("running/trail") and rows[1].contains("no GPS")
      # paris: no start at all
    check rows[1].find("no GPS") < rows[1].find("paris") # (and before the path)
    check not shown(db, "--all").lines.texts[1].contains("no GPS") # (not without -v)
    check shown(db, "--all").lines.texts[2].contains("cycling") and
      not shown(db, "--all").lines.texts[2].contains("cycling/road")

  test "saving is logged":
    let db = world("shownlog")
    let path = dir / "shownlog" / "nch.log"
    let g = testGlobals(db, log = openLog(path))
    check listCommand.run(g, @["--first", "1", "--select"]) == exitOk
    g.log.close()
    let text = readFile(path)
    check text.contains("activities") and text.contains("saved") and
      text.contains("1 activity")

proc named(db: string) =
  ## lisbon1: "São Pedro and back" from Lisboa; lisbon2 (bob): "São Pedro and back" from Almada; paris: no name, no start.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute(
    """update activity_all set name = 'São Pedro and back', start_place = 'Lisboa'
    where file_id in (select id from file where name = 'lisbon1')"""
  )
  s.db.execute(
    """update activity_all set name = 'São Pedro and back', start_place = 'Almada'
    where file_id in (select id from file where name = 'lisbon2')"""
  )

suite "list: --names":
  test "the text is found in the name, without regard to case or accents; alternatives":
    let db = world("names", true)
    named(db)
    discard save(db, "--names", "sao pedro")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--names", "SÃO", "nothing") # (either word)
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--names", "são pedro")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--names", "vuelta")
    check chosen(db).len == 0
    discard save(db, "--names", "and back")
    check chosen(db) == @["lisbon1", "lisbon2"]
  test "what is searched is what is shown, \"Place / Name\": the place, the name, or both":
    let db = world("names-shown", true)
    named(db)
    discard save(db, "--names", "LISBOA")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--names", "almada", "lisboa")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--names", "almada / são")
    check chosen(db) == @["lisbon2"]
    discard save(db, "--names", "/ são pedro")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--names", "lisboa", "--tags", "nothing")
    check chosen(db).len == 0
  test "a number is text: no activity is known by its number":
    let db = world("names-number", true)
    named(db)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    let paris = s.db.scalar(
      int64,
      "select a.id from activity a join file f on f.id = a.file_id where f.name = 'paris'",
    )
    s.close()
    discard save(db, "--names", $paris)
    check chosen(db).len == 0
  test "none: no name (null or empty)":
    let db = world("none")
    named(db)
    discard save(db, "--names", "none")
    check chosen(db) == @["paris"]
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("update activity_all set name = '' where name is null")
    s.db.execute(
      "update activity_all set start_place = 'Paris' where file_id in (select id from file where name = 'paris')"
    )
    s.close()
    discard save(db, "--names", "none")
    check chosen(db) == @["paris"] # ('' counts too, and a place alone is no name)
  test "previous: shown the same as the selected activity, place and name":
    let db = world("refs", true)
    named(db)
    discard
      save(db, "--tags", "sport:cycling*", "--last", "1") # lisbon1 is the selection
    check chosen(db) == @["lisbon1"]
    discard save(db, "--names", "previous")
    check chosen(db) == @["lisbon1"] # Lisboa only: not Almada, with the same name
  test "latest: the newest activity that meets the other criteria, whole":
    let db = world("latest", true)
    named(db)
    discard save(db, "--names", "latest") # the newest is paris: nothing shown
    check chosen(db) == @["paris"]
  test "a quote in a name is a character: found, found whole by previous, and a hostile text is only text":
    let db = world("quotes", true)
    named(db)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      """update activity_all set name = 'O''Higgins Park', start_place = 'Providencia'
      where file_id in (select id from file where name = 'lisbon1')"""
    )
    s.close()
    discard save(db, "--names", "o'higgins")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--tags", "sport:cycling*", "--last", "1")
    discard save(db, "--names", "previous") # the whole name, quote and all
    check chosen(db) == @["lisbon1"]
    discard save(db, "--names", "x'; drop table activity; --")
    check chosen(db).len == 0
    let after =
      openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      after.close()
    check after.db.scalar(int, "select count(*) from activity") == 3
  test "-v shows the start place and the name":
    let db = world("shownnames", true)
    named(db)
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let p = parseArgs(@["-v", "--all"], utc(), values = values)
    let rows = listActivities(st, p.params, utc(), dwColour).printed.texts
    check rows[0].contains("  from") and rows[0].endsWith("path")
    check rows[3].contains("Lisboa") and rows[3].contains("São Pedro and back")
      # lisbon1
    check rows[2].contains("Almada") and rows[2].contains("São Pedro and back")
      # lisbon2 (bob's)
    check not rows[1].contains("Lisboa") and not rows[1].contains("Almada") # paris

suite "list: --paths":
  proc seen(db, tag, path: string) =
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    s.db.execute(
      """insert into seen_file(user_id, path, size_bytes, modified_epoch, file_id)
      select f.user_id, :path, 1, 1, f.id from file f where f.name = :name""",
      path = path,
      name = tag,
    )

  test "the text is found in a path the file was seen at, or in its name; case and accents ignored; alternatives":
    let db = world("paths")
    seen(db, "lisbon1", "/home/andrew/fit/bike/Bowman/2018-07-01-ride.fit")
    seen(db, "lisbon1", "/home/andrew/fit/copia/Cámara/2018-07-01-ride.fit")
      # (a copy: the file has two paths)
    seen(db, "paris", "/home/andrew/fit/run/2018-08-27-run.fit")
    discard save(db, "--paths", "BOWMAN")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--paths", "camara") # (the second path of lisbon1)
    check chosen(db) == @["lisbon1"]
    discard save(db, "--paths", "fit/run")
    check chosen(db) == @["paris"]
    discard save(db, "--paths", "bowman", "fit/run")
    check chosen(db) == @["lisbon1", "paris"]
    discard save(db, "--paths", "nothing")
    check chosen(db).len == 0
  test "a file with no path seen is found by its name; --paths combines with the others by 'and'":
    let db = world("pathname")
    discard save(db, "--paths", "PARIS")
    check chosen(db) == @["paris"]
    seen(db, "lisbon1", "/x/bike/a.fit")
    seen(db, "paris", "/x/bike/b.fit")
    discard save(db, "--paths", "/x/bike")
    check chosen(db) == @["lisbon1", "paris"]
    discard save(db, "--paths", "/x/bike", "--tags", "sport:running*")
    check chosen(db) == @["paris"]
  test "--paths has a path column, as -v has":
    let db = world("pathfound")
    seen(db, "lisbon1", "/x/bike/a.fit")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let rows = listActivities(
      st,
      parseArgs(@["--paths", "bike"], utc(), values = values).params,
      utc(),
      dwColour,
    ).printed.texts
    check rows[0].endsWith("from  path")
    check rows[1].endsWith("/x/bike/a.fit")
  test "-v has a path column, last":
    let db = world("pathcolumn")
    seen(db, "lisbon1", "/x/bike/a.fit")
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let rows = listActivities(
      st, parseArgs(@["-v", "--all"], utc(), values = values).params, utc(), dwColour
    ).printed.texts
    check rows[0].endsWith("path") and rows[^2].endsWith("/x/bike/a.fit")
      # (lisbon1, the oldest: the last row)

suite "list: --invert":
  test "everything that fails to match, including what has nothing recorded":
    let db = world("invert", true)
    discard save(db, "--tags", "sport:cycling*")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--tags", "sport:cycling*", "--invert")
    check chosen(db) == @["paris"]
    discard save(db, "--tags", "sport:*:road", "--invert")
      # (lisbon2 has no sub-sport: it fails to match)
    check chosen(db) == @["lisbon2", "paris"]
  test "all the criteria together: not (cycling and in July)":
    let db = world("invertall", true)
    discard save(db, "--tags", "sport:cycling*", "--starts", "..2018-07-31")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--tags", "sport:cycling*", "--starts", "..2018-07-31", "--invert")
    check chosen(db) == @["lisbon2", "paris"]
  test "names, starts and gps are inverted too; an activity not named yet fails to match":
    let db = world("invertnames", true)
    named(db)
    discard save(db, "--names", "pedro", "--invert")
    check chosen(db) == @["paris"]
    discard save(db, "--gps", "--invert")
      # (the test activities have routes but no coords: none has gps)
    check chosen(db) == @["lisbon1", "lisbon2", "paris"]
  test "--first takes the newest of the inverted; latest is found before inverting":
    let db = world("invertlimits", true)
    discard save(db, "--tags", "sport:cycling*", "--invert", "--first", "1")
    check chosen(db) == @["paris"]
    discard save(db, "--from", "latest", "--radius", "50km", "--invert")
      # latest is paris: everything else
    check chosen(db) == @["lisbon1", "lisbon2"]
  test "--invert alone is refused":
    let db = world("invertalone")
    check list(db, "--invert") == exitUsage

suite "list: --climbs":
  proc climbs(db: string) =
    ## Two climbs called Sintra (200 m and 100 m) and one called Cabo da Roca; lisbon1 rode Sintra₁ and Cabo da Roca,
    ## lisbon2 (bob's) rode Sintra₂, paris rode nothing.
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    for (name, gain) in [("Sintra", 200.0), ("Sintra", 100.0), ("Cabo da Roca", 50.0)]:
      s.db.execute(
        "insert into sector(length_m, name, route) values (1000, :name, GeomFromText('LINESTRING Z(0 0 0, 0.01 0 10)', 4326))",
        name = name,
      )
      s.db.climbOfLast(gain, 5.0)
      assignNumber(s, lastInsertId(s.db))
    for (tag, sector) in [("lisbon1", 1), ("lisbon1", 3), ("lisbon2", 2)]:
      s.db.execute(
        """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
        select :sectorId, a.id, 1, 61, 60, 0 from activity a join file f on f.id = a.file_id where f.name = :name""",
        sectorId = sector,
        name = tag,
      )

  test "the activities that have an effort on a climb whose name has the text; case and accents ignored":
    let db = world("climbfind", true)
    climbs(db)
    discard save(db, "--climbs", "SINTRA")
    check chosen(db) == @["lisbon1", "lisbon2"]
    discard save(db, "--climbs", "cabo da roca")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--climbs", "sintra")
    check chosen(db) == @["lisbon1", "lisbon2"]
  test "the name as shown, number and all, picks one of a family (typed with a subscript or without)":
    let db = world("climbone", true)
    climbs(db)
    discard save(db, "--climbs", "sintra₁")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--climbs", "sintra 2")
    check chosen(db) == @["lisbon2"]
    discard save(db, "--climbs", "sintra2", "cabo") # either
    check chosen(db) == @["lisbon1", "lisbon2"]
  test "retired climbs are found too; it combines with the others; --invert gives the rides that did not":
    let db = world("climbretired", true)
    climbs(db)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("update sector set retired = 1 where id = 1")
    s.close()
    discard save(db, "--climbs", "sintra₁")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--climbs", "sintra", "--tags", "sport:running*")
    check chosen(db).len == 0
    discard save(db, "--climbs", "sintra", "--invert")
    check chosen(db) == @["paris"]
  test "text that is in no climb's name is an error, and nothing is changed":
    let db = world("climbnone")
    climbs(db)
    discard save(db, "--tags", "sport:cycling*")
    check list(db, "--climbs", "nowhere", "--select") == exitFailure
    check chosen(db) == @["lisbon1"]

suite "list: --climb-time":
  proc climbTimes(db: string) =
    ## The climbs of `--climbs` (two Sintra and one Cabo da Roca), every activity the default user's; on Sintra₁,
    ## lisbon1 has two efforts (60 s, then 120 s: it went up twice) and lisbon2 one of 90 s.
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    for (name, gain) in [("Sintra", 200.0), ("Sintra", 100.0), ("Cabo da Roca", 50.0)]:
      s.db.execute(
        "insert into sector(length_m, name, route) values (1000, :name, GeomFromText('LINESTRING Z(0 0 0, 0.01 0 10)', 4326))",
        name = name,
      )
      s.db.climbOfLast(gain, 5.0)
      assignNumber(s, lastInsertId(s.db))
    for (tag, start, elapsed) in [
      ("lisbon1", 1, 60), ("lisbon1", 100, 120), ("lisbon2", 1, 90)
    ]:
      s.db.execute(
        """insert into effort(sector_id, activity_id, start_epoch, finish_epoch, elapsed_s, start_m)
        select 1, a.id, :start, :start + :elapsed, :elapsed, 0 from activity a join file f on f.id = a.file_id
        where f.name = :name""",
        start = start,
        elapsed = elapsed,
        name = tag,
      )

  proc shown(db: string, args: varargs[string]): seq[string] =
    let st = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      st.close()
    let p = parseArgs(@args, utc(), values = values)
    doAssert p.problem == "", p.problem
    listActivities(st, p.params, utc(), dwColour).printed.texts

  test "the climbs are brought up to date first (and only when the value is asked about)":
    proc logged(db: string, args: varargs[string]): string =
      let path = db.parentDir / "nch.log"
      removeFile(path)
      var g = testGlobals(db)
      g.log = openLog(path)
      discard listCommand.run(g, @args)
      g.log.close()
      readFile(path)

    let db = world("climbtimeupkeep", true)
    climbTimes(db)
    check "climbs" notin logged(db, "--all")
    let text = logged(db, "--climb-time", "sintra₁", "..1h")
    check "climbs for " in text or "the climbs of " in text
    check climbTimeNeeds(values) == @["climb-names"]

  test "a ride is found if any of its efforts on the climb is in the range":
    let db = world("climbtime", true)
    climbTimes(db)
    discard save(db, "--climb-time", "sintra₁", "..80s")
    check chosen(db) == @["lisbon1"]
    discard save(db, "--climb-time", "sintra 1", "100s..")
    check chosen(db) == @["lisbon1"] # (its second effort)
    discard save(db, "--climb-time", "sintra₁", "70s..100s")
    check chosen(db) == @["lisbon2"]
    discard save(db, "--climb-time", "cabo", "..1h")
    check chosen(db).len == 0

  test "its column shows the efforts in the range, oldest first; it sorts by the fastest of them":
    let db = world("climbtimecolumn", true)
    climbTimes(db)
    let all =
      shown(db, "--climb-time", "sintra₁", "..1h", "--sort", "climb-time:sintra₁")
    check all[0].contains("   climb-time  ")
    check all[1].endsWith("  1m00s 2m00s") # (lisbon1, the fastest: at the top)
    check all[2].endsWith("        1m30s") # (lisbon2)
    # with a range, a ride is sorted by its best effort in it: lisbon1's 60 s is not, so lisbon2's 90 s is the fastest
    let slow =
      shown(db, "--climb-time", "sintra₁", "80s..", "--sort", "climb-time:sintra₁")
    check slow[1].endsWith("       1m30s") # (lisbon2: at the top, the fastest)
    check slow[2].endsWith("       2m00s") # (lisbon1, only the effort in the range)

  test "an order by a climb's time is kept as the rides' places: the climb renamed or gone, the selection still lists":
    let db = world("climbtimekept", true)
    climbTimes(db)
    discard shown(
      db, "--climb-time", "sintra₁", "..1h", "--sort", "climb-time:sintra₁",
      "--select",
    )
    let kept = shown(db).filterIt(it.startsWith("20"))
    check kept.len == 2
    block:
      let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
      defer:
        s.close()
      s.db.execute("delete from sector")
    let after = shown(db)
    check after.filterIt(it.startsWith("20")).mapIt(it[0 .. 15]) ==
      kept.mapIt(it[0 .. 15])
    check not after[0].contains("climb-time")
      # (the columns always shown: the order is kept, not its keys)

  test "a name that means several climbs is an error that lists them; selected is the climbs selection's one":
    let db = world("climbtimenames", true)
    climbTimes(db)
    check save(db, "--climb-time", "sintra", "..1h") == 1
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let find = values.filterIt(it.name == "climb-time")[0].item.get.find
    try:
      discard find(s, "sintra")
      check false
    except StoreError as e:
      check e.msg.contains("Sintra₁ (1.0km, +200m), Sintra₂ (1.0km, +100m)")
      check e.msg.contains("typed as a digit: `sintra 1` for Sintra₁")
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:u, 2, 0)",
      u = s.userId,
    )
    check find(s, "selected") == 2
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:u, 1, 1)",
      u = s.userId,
    )
    expect StoreError:
      discard find(s, "selected")
