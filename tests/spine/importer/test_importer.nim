import std/[options, os, sequtils, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/hashing/hashing
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/[activity, stretch]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/format/fit/[load, time]
import nimchoo/pkg/spine/importer/[importer, readers, riding]
import nimchoo/pkg/spine/series/step
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, choochoo, fitbuilder, rides, shims]

const
  profilePath = sdkProfile
  ride = testSource / "personal/2018-08-27-rec.fit"
  multisport = testSource / "python-fitparse/" & "activity-large-fenxi2-multisport.fit"
  base = 900_000_000

let p = loadProfile(profilePath)

proc openAll(path: string, user = defaultUser): Session =
  ## The whole schema.
  openSession(
    path,
    allFragments,
    (if user.len > 0: some(user) else: none(string)),
    access = allAccess,
    extensions = extensions,
  )

let dir = getTempDir() / "nch-test-import"

proc tempDb(name: string): string =
  createDir(dir)
  result = dir / name & ".db"
  removeFile(result)

proc count(s: Session, table: string): int =
  s.db.scalar(int, "select count(*) from " & table)

proc importPath(s: Session, path: string): (ImportResult, seq[Warning]) =
  var ws: seq[Warning]
  let r = s.importFile(p, extractFilename(path), readBytes(path), ws)
  (r, ws)

# a small hand-built activity: three coordinates, one session
let tiny = fitFile(
  defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)]) & b(0) & le32(
    base
  ) & le32(536870912) & le32(-1073741824) & b(0) & le32(base + 1) & le32(536870912) &
    le32(-1073741824) & b(0) & le32(base + 2) & le32(536870912) & le32(-1073741824) &
    defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)]) & b(1) &
    le32(base + 2) & le32(base) & b(2)
)

# three stretches of riding (the timer stopped and restarted by hand): 5, 4 and 3 coordinates,
# paused for 6 s and 7 s between them
let threeStretches = block:
  func rec(t, i: int): seq[byte] =
    b(0) & le32(base + t) & le32(536870912 + 100 * i) & le32(-1073741824)
  func timer(t, kind: int): seq[byte] =
    b(5) & le32(base + t) & b(0, kind, 0)
  var body = defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)])
  body.add defn(
    5, 21, @[(253, 4, uint32T), (0, 1, enumT), (1, 1, enumT), (3, 1, enumT)]
  )
  for (from0, to0) in [(0, 4), (10, 13), (20, 22)]:
    body.add timer(from0, 0)
    for t in from0 .. to0:
      body.add rec(t, t)
    body.add timer(to0, 4)
  body.add defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)])
  body.add b(1) & le32(base + 22) & le32(base) & b(2)
  fitFile(body)

# one session, two rides: the timer stopped by hand, and started again 14 hours later
let twoDays = block:
  func rec(t, i: int): seq[byte] =
    b(0) & le32(base + t) & le32(536870912 + 100 * i) & le32(-1073741824)
  func timer(t, kind: int): seq[byte] =
    b(5) & le32(base + t) & b(0, kind, 0)
  var body = defn(0, 20, @[(253, 4, uint32T), (0, 4, sint32T), (1, 4, sint32T)])
  body.add defn(
    5, 21, @[(253, 4, uint32T), (0, 1, enumT), (1, 1, enumT), (3, 1, enumT)]
  )
  for (from0, to0) in [(0, 4), (50_400, 50_403)]:
    body.add timer(from0, 0)
    for t in from0 .. to0:
      body.add rec(t, t)
    body.add timer(to0, 4)
  body.add defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)])
  body.add b(1) & le32(base + 50_403) & le32(base) & b(2)
  fitFile(body)

suite "import: a session cut in two":
  test "a break of more than 12 hours: two activities of one session, numbered by part, the break in neither":
    let s = openAll(tempDb("twodays"))
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.importFile(p, "twodays.fit", twoDays, ws)
    check r.outcome == ioImported and r.activities == 2
    check s.db.query(
      (int, int, int64, int64),
      "select session, part, start_epoch - :t0, end_epoch - :t0 from activity order by part",
      t0 = int64(fitToUnix(FitTime(base))),
    ) == @[(0, 0, 0'i64, 4'i64), (0, 1, 50_400'i64, 50_403'i64)]
    check s.count("ride_break") == 0

suite "import: a real ride":
  test "one activity and all its coordinates":
    let s = openAll(tempDb("ride"))
    defer:
      s.close()
    let (r, ws) = s.importPath(ride)
    check r.outcome == ioImported
    check r.activities == 1
    check r.coords == 2099
    check r.stretches == 1 # its 20 timer sectors are auto-pauses the rider did not leave
    check ws.len == 0
    check s.count("ride_break") > 0 # (its pauses)
    check s.count("file") == 1
    check s.count("activity") == 1
    s.db.materialise()
    check s.count("coords") == 2099
    check s.db.scalar(int, "select start_epoch from activity") == 1535373814
    check abs(s.db.scalar(float, "select distance_m from activity") - 11978.11) <
      0.01 * 11978.11 # (ours, from the records: within 1% of the session's total)
    check s.db.scalar(int, "select count(*) from coords where alt is null") == 2099
      # (this device recorded no altitude)

  test "the route has a part for each stretch, and is where the points are":
    let s = openAll(tempDb("ride-route"))
    defer:
      s.close()
    discard s.importPath(ride)
    check s.count("route") == 1
    check s.db.scalar(int, "select NumGeometries(geom) from route") == 1
    check s.db.scalar(int, "select ST_NPoints(geom) from route") == 2099
    # every point is within the route's bounding box (to the rounding of 7 decimals), and the route is about as long as the ride
    s.db.materialise()
    check s.db.scalar(
      int,
      """select count(*) from coords c, route r where
      c.lon < MbrMinX(r.geom) - 1e-6 or c.lon > MbrMaxX(r.geom) + 1e-6 or
      c.lat < MbrMinY(r.geom) - 1e-6 or c.lat > MbrMaxY(r.geom) + 1e-6""",
    ) == 0
    let km = s.db.scalar(float, "select GeodesicLength(geom) from route") / 1000
    check km > 8 and km < 14 # (the device says 11.98 km)

  test "the coordinates are in degrees, at the right times":
    let s = openAll(tempDb("ride-coords"))
    defer:
      s.close()
    discard s.importPath(ride)
    s.db.materialise()
    let first = s.db.scalar(
      tuple[t: int64, lat, lon: float],
      "select t, lat, lon from coords order by t limit 1",
    )
    check first.t == 1535373814
    check abs(first.lat - (-398821890.0 * 180.0 / 2147483648.0)) < 1e-9
    check abs(first.lon - (-842376459.0 * 180.0 / 2147483648.0)) < 1e-9
    check s.db.scalar(
      int, "select min(t) = (select start_epoch from activity) from coords"
    ) == 1

  test "importing the same file again does nothing":
    let s = openAll(tempDb("twice"))
    defer:
      s.close()
    discard s.importPath(ride)
    let (r, _) = s.importPath(ride)
    check r.outcome == ioDuplicate
    check r.activities == 0
    check s.count("file") == 1
    check s.count("activity") == 1
    s.db.materialise()
    check s.count("coords") == 2099

  test "the same content under another name is the same file":
    let s = openAll(tempDb("renamed"))
    defer:
      s.close()
    discard s.importPath(ride)
    var ws: seq[Warning]
    let r = s.importFile(p, "copy.fit", readBytes(ride), ws)
    check r.outcome == ioDuplicate

  test "each user has their own copy":
    let path = tempDb("users")
    let a = openAll(path)
    a.db.execute("insert into user(name) values ('bob')")
    discard a.importPath(ride)
    a.close()
    let b = openAll(path, "bob")
    defer:
      b.close()
    let (r, _) = b.importPath(ride)
    check r.outcome == ioImported
    check b.count("file") == 2
    check b.count("activity") == 2
    check b.db.scalar(
      int,
      "select count(distinct f.user_id) from activity a join file f on f.id = a.file_id",
    ) == 2

suite "import: several sessions":
  test "a multisport file gives an activity per session":
    let s = openAll(tempDb("multi"))
    defer:
      s.close()
    let (r, _) = s.importPath(multisport)
    check r.activities == 7
    check s.count("activity") == 7
    s.db.materialise()
    check s.count("coords") == r.coords
    check r.coords > 20000
    check s.db.scalar(int, "select count(distinct session) from activity") == 7
    # the time ranges follow one another
    check s.db.scalar(
      int,
      """select count(*) from activity a join activity b
      on b.start_epoch > a.start_epoch and b.start_epoch < a.end_epoch""",
    ) == 0
    # every coordinate lies in the activity it belongs to (or before the first)
    check s.db.scalar(
      int,
      """select count(*) from coords c join activity a
      on a.id = c.activity_id where c.t > a.end_epoch + 1""",
    ) == 0

suite "import: files that cannot be imported":
  test "a small hand-built file":
    let s = openAll(tempDb("tiny"))
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.importFile(p, "tiny.fit", tiny, ws)
    check r.coords == 3
    s.db.materialise()
    check s.db.scalar(string, "select lat || ' ' || lon from coords limit 1") ==
      "45.0 -90.0"

  test "the start of an activity is its first position and the end its last, as points":
    let s = openAll(tempDb("start"))
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(p, "tiny.fit", tiny, ws)
    check s.db.scalar(
      string, "select ST_Y(start_point) || ' ' || ST_X(start_point) from activity"
    ) == "45.0 -90.0"
    check s.db.scalar(int, "select count(*) from idx_activity_all_start_point") == 1
      # (and it is indexed)
    # a real ride: the same as the first row of its coordinates
    discard s.importPath(ride)
    s.db.materialise()
    check s.db.scalar(
      int,
      """select count(*) from activity a where a.start_point is not null and
      ST_X(a.start_point) = (select lon from coords where activity_id = a.id order by t limit 1) and
      ST_Y(a.start_point) = (select lat from coords where activity_id = a.id order by t limit 1) and
      ST_X(a.end_point) = (select lon from coords where activity_id = a.id order by t desc limit 1) and
      ST_Y(a.end_point) = (select lat from coords where activity_id = a.id order by t desc limit 1)""",
    ) == 2

  test "the start is the first position; the start place and the name are not made at import (they are null until named)":
    let s = openAll(tempDb("placed"))
    defer:
      s.close()
    discard s.importPath(ride)
    check s.db.scalar(
      int, "select count(*) from activity where start_point is not null"
    ) == 1
    check s.db.scalar(
      int, "select count(*) from activity where start_place is null and name is null"
    ) == 1

  test "no positions, no start":
    let s = openAll(tempDb("nostart"))
    defer:
      s.close()
    let noGps = fitFile(
      defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)]) & b(1) &
        le32(base + 2) & le32(base) & b(2)
    )
    var ws: seq[Warning]
    let r = s.importFile(p, "nogps.fit", noGps, ws)
    check r.activities == 1 and r.coords == 0
    check s.db.scalar(int, "select count(*) from activity where start_point is null") ==
      1
    check s.db.scalar(int, "select count(*) from idx_activity_all_start_point") == 0

  test "a file with no activity writes nothing":
    let s = openAll(tempDb("noact"))
    defer:
      s.close()
    let noSession = fitFile(defn(0, 20, @[(253, 4, uint32T)]) & b(0) & le32(base))
    var ws: seq[Warning]
    expect ImportError:
      discard s.importFile(p, "x.fit", noSession, ws)
    check s.count("file") == 0
    check s.count("activity") == 0

  test "a file that is not a FIT file writes nothing":
    let s = openAll(tempDb("junk"))
    defer:
      s.close()
    var ws: seq[Warning]
    expect FitError:
      discard s.importFile(p, "x.fit", b(1, 2, 3), ws)
    check s.count("file") == 0

  test "a route has a part for each stretch, with every point in some part":
    let s = openAll(tempDb("route-parts"))
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(p, "three.fit", threeStretches, ws)
    check s.db.scalar(int, "select NumGeometries(geom) from route") == 3
    check s.db.scalar(int, "select ST_NPoints(geom) from route") == 12

  test "a failure part way leaves no rows behind":
    let s = openAll(tempDb("rollback"))
    defer:
      s.close()
    s.db.execute("drop table route_cell") # an insert will fail
    var ws: seq[Warning]
    expect StoreError:
      discard s.importFile(p, "tiny.fit", tiny, ws)
    check s.count("file") == 0
    check s.count("activity") == 0
    # and the connection is usable afterwards
    s.db.execute("create table route_cell(x)")

proc allStretches(s: Session): seq[seq[Span]] =
  ## The stretches of each activity, in the order of their ids.
  for id in s.db.query(int64, "select id from activity order by id"):
    result.add readStretches(s.db, ActivityId(id))

suite "import: the riding and its breaks":
  test "the breaks are stored in order; the stretches made from them cover every coordinate":
    let s = openAll(tempDb("breaks"))
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(p, "three.fit", threeStretches, ws)
    let stretches = s.allStretches[0]
    check stretches.len == 3
    for k in 1 .. stretches.high:
      check int64(stretches[k - 1].endT) < int64(stretches[k].startT)
    # the time between stretches is the time the timer was off
    var off = 0'i64
    for k in 1 .. stretches.high:
      off += stretches[k].startT - stretches[k - 1].endT
    check off == 13
    s.db.materialise()
    for (t) in s.db.query(tuple[t: int64], "select t from coords"):
      check stretches.countIt(int64(it.startT) <= t and t <= int64(it.endT)) == 1

  test "the real ride's auto-pauses are pauses: one stretch from its first start to its last stop":
    let s = openAll(tempDb("ride-stretch"))
    defer:
      s.close()
    discard s.importPath(ride)
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    let (riding, breaks) = readBreaks(s.db, id)
    check breaks.len > 0 and breaks.allIt(it.kind == bkPause)
    check readStretches(s.db, id) == @[riding]
    s.db.materialise()
    check s.db.scalar(
      int,
      "select count(*) from coords c, activity a where c.t < a.riding_start_epoch or c.t > a.riding_end_epoch",
    ) == 0
    check s.db.scalar(int, "select count(*) from coords") == 2099

  test "a multisport file has a riding for each activity, and the count of stretches is theirs":
    let s = openAll(tempDb("multi"))
    defer:
      s.close()
    let (r, _) = s.importPath(multisport)
    check s.count("activity") == 7
    var n = 0
    for st in s.allStretches:
      n += st.len
    check r.stretches == n

suite "import: decoding apart from writing":
  test "decodeFile needs no database: activities, their routes as bytes, and the warnings":
    var ws: seq[Warning]
    let d = decodeFile(readersOf(p), fmFit, tiny, ws)
    check d.activities.len == 1 and d.routes.len == 1
    check d.activities[0].coords.len == 3
    check d.routes[0].isSome and d.routes[0].get.len == 9 + 9 + 3 * 16
      # one line of three points
    check ws.len == 0

  test "a real ride: the route has a point for each coordinate":
    var ws: seq[Warning]
    let d = decodeFile(readersOf(p), fmFit, readBytes(ride), ws)
    check d.activities[0].coords.len == 2099 and
      d.activities[0].samples[rdHeartRate].len == 2099
    check d.routes[0].get.len == 9 + 1 * 9 + 2099 * 16 # one stretch

  test "a file that cannot be used raises, and the warnings so far are kept":
    var ws: seq[Warning]
    expect FitError:
      discard decodeFile(readersOf(p), fmFit, b(1, 2, 3), ws)
    let noSession = fitFile(defn(0, 20, @[(253, 4, uint32T)]) & b(0) & le32(base))
    expect ImportError:
      discard decodeFile(readersOf(p), fmFit, noSession, ws)

  test "knownFile finds a file by its content, only for the user it was imported for":
    let path = tempDb("known")
    let a = openAll(path)
    a.db.execute("insert into user(name) values ('bob')")
    var ws: seq[Warning]
    let digest = sha256Hex(tiny)
    check knownFile(a, digest).isNone
    let r = a.importFile(p, "tiny.fit", tiny, ws)
    check knownFile(a, digest) == some(r.fileId)
    a.close()
    let b2 = openAll(path, "bob")
    defer:
      b2.close()
    check knownFile(b2, digest).isNone

  test "writeDecoded writes what importFile does, and only that":
    let one = openAll(tempDb("write1"))
    let two = openAll(tempDb("write2"))
    defer:
      one.close()
      two.close()
    var ws: seq[Warning]
    let viaFile = one.importFile(p, "r.fit", readBytes(ride), ws)
    var ws2: seq[Warning]
    let d = decodeFile(readersOf(p), fmFit, readBytes(ride), ws2)
    let viaParts =
      two.writeDecoded("r.fit", sha256Hex(readBytes(ride)), d, @[seriesStep])
    check viaParts.outcome == ioImported and viaParts.coords == viaFile.coords and
      viaParts.stretches == viaFile.stretches and
      viaParts.activities == viaFile.activities
    for table in ["file", "activity", "series", "ride_break", "route"]:
      check one.count(table) == two.count(table)
    one.db.materialise()
    two.db.materialise()
    check one.db.scalar(string, "select sum(lon) || ',' || sum(lat) from coords") ==
      two.db.scalar(string, "select sum(lon) || ',' || sum(lat) from coords")
    # and nothing is written if the writing fails part way
    let three = openAll(tempDb("write3"))
    defer:
      three.close()
    three.db.execute("drop table route_cell")
    expect StoreError:
      discard three.writeDecoded("r.fit", "x", d, @[])
    check three.count("file") == 0
