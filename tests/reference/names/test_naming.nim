import std/[options, sequtils, strutils, times, unittest]
import nimchoo/core/[errors, ids, line]
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/zoneinfo/zoneinfo
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/resource/download/[fetch, handle]
import nimchoo/pkg/spine/importer/named
import nimchoo/pkg/reference/names/[countries, naming]
import nimchoo/pkg/reference/roads/roads
import ../../support/[arrays, namesdata, shims]

const home = (-70.65, -33.46) # Santiago
const barnechea = (-70.52, -33.35) # Lo Barnechea, about 18 km away

proc addActivity(
    s: Store, tag: string, startT: int, points: openArray[(float, float)]
) =
  ## An activity along the points (lon, lat), a position about every 50 m.
  let u = s.db.scalar(int64, "select id from user where name = 'default'")
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :sha256, 0)",
    userId = u,
    name = tag,
    sha256 = tag,
  )
  let f = s.db.scalar(int64, "select max(id) from file")
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (:fileId, 0, :startT, :endT, :startT, :endT)",
    fileId = f,
    startT = startT,
    endT = startT + 10000,
  )
  let a = s.db.scalar(int64, "select max(id) from activity")
  var t = startT
  var coords: seq[Coord]
  for k in 0 ..< points.high:
    let (x0, y0) = points[k]
    let (x1, y1) = points[k + 1]
    let n = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) / 0.0005))
    for i in 0 ..< n:
      coords.add Coord(
        t: UnixTime(t),
        lon: x0 + (x1 - x0) * i.float / n.float,
        lat: y0 + (y1 - y0) * i.float / n.float,
      )
      inc t
  s.db.putTrack(a, coords)

proc world(name: string): tuple[names: Names, st: Store, net: Net] =
  let net = Net(chile: @[santiago, sanCristobal, pass, lake, barrio].join("\n") & "\n")
  let (st, dir) = fresh(name)
  (newNames(st, newDownloads(dir, envOf(net), silent())), st, net)

proc nameAll(
    st: Store,
    names: Names,
    progress: proc(done, total: int) {.closure, raises: [].} = nil,
): Named =
  ## Name what is to be named, with the tests' rules of the time zones.
  var zones = openZones(testZones)
  ensureActivityNames(st, names, newRoads(st, names.dl), zones, progress)

suite "names: naming the activities":
  test "activities with no name get a start and a name, once; the order is the order they began":
    let w = world("once")
    defer:
      w.st.close()
    w.st.addActivity("later", 2_000_000, [home, barnechea, home])
    w.st.addActivity("earlier", 1_000_000, [home, barnechea])
    check pending(w.st) == @[ActivityId(2), ActivityId(1)]
    var seen: seq[int]
    let r = nameAll(
      w.st,
      w.names,
      proc(done, total: int) {.closure, raises: [].} =
        seen.add done
      ,
    )
    check r == Named(total: 2, named: 2)
    check seen == @[1, 2]
    check w.st.db.scalar(string, "select name from activity where id = 1") ==
      "Lo Barnechea and back"
    check w.st.db.scalar(string, "select name from activity where id = 2") ==
      "to Lo Barnechea"
    check w.st.db.scalar(string, "select start_place from activity where id = 2") ==
      "Santiago"
    check pending(w.st).len == 0
    let gets = w.net.gets.len
    check nameAll(w.st, w.names) == Named() # nothing left to do
    check w.net.gets.len == gets
  test "an activity with nothing to say is '' (named: not null), and one with only a start is counted so":
    let w = world("nothing")
    defer:
      w.st.close()
    w.st.addActivity("nowhere", 1_000_000, [(-71.0, -40.0), (-71.01, -40.0)])
      # nothing near
    w.st.addActivity("short", 2_000_000, [home, (-70.65, -33.455), home])
      # local: "at Santiago"
    let r = nameAll(w.st, w.names)
    check r == Named(total: 2, named: 1, nothing: 1, zones: Zoned(noZone: 1))
      # (nowhere has no places, and so no zone)
    check w.st.db.scalar(
      string, "select coalesce(name, '-') from activity where id = 1"
    ) == ""
    check w.st.db.scalar(Option[string], "select zone from activity where id = 1").isNone
      # (no zone is null: '' is only for a name, looked at with nothing to say)
    check w.st.db.scalar(string, "select name from activity where id = 2") ==
      "at Santiago"
  test "a stretch with a bad GPS fix is counted, with its file; the other stretch still names the ride":
    let w = world("gps errors")
    defer:
      w.st.close()
    w.st.addActivity("a", 1_000_000, [home, barnechea, home])
    let u = w.st.db.scalar(int64, "select id from user where name = 'default'")
    w.st.db.execute(
      "insert into seen_file(user_id, path, size_bytes, modified_epoch, file_id) values (:userId, '/rides/a.fit', 1, 1, 1)",
      userId = u,
    )
    # (the route: the loop, as one stretch, and a stretch with a fix on the other side of the world: it ends the route,
    # so the ride is "one way" to it, and the search at the turning point is the one that cannot be made)
    var good = ""
    for k, (x, y) in [home, (-70.40, -33.46), (-70.40, -33.35), (-70.65, -33.35), home]:
      good.add (if k > 0: ", " else: "") & $x & " " & $y
    w.st.db.execute(
      "insert into route(activity_id, geom) values (1, GeomFromText(:wkt, 4326))",
      wkt = "MULTILINESTRING((" & good & "), (-70.45 -33.40, 110 10))",
    )
    let r = nameAll(w.st, w.names)
    check r.gpsErrors == @[GpsErrors(where: "/rides/a.fit", searches: 1)]
    check r.gpsErrorCount == 1
  test "no positions at all: '' too":
    let w = world("nogps")
    defer:
      w.st.close()
    let u = w.st.db.scalar(int64, "select id from user where name = 'default'")
    w.st.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, 'x', 'x', 0)",
      userId = u,
    )
    w.st.db.execute(
      "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) values (1, 0, 1, 2, 1, 2)"
    )
    check nameAll(w.st, w.names).nothing == 1
    check w.st.db.scalar(string, "select coalesce(name, '-') from activity") == ""
  test "offline with nothing loaded: nothing is fetched, the activity is left (null), and a later run names it":
    let w = world("offline")
    defer:
      w.st.close()
    w.st.addActivity("a", 1_000_000, [home, barnechea, home])
    var names = w.names
    names.dl.offline = true
    let r = nameAll(w.st, names)
    check r.left == 1 and r.nothing == 0 and r.named == 0
    check r.unnamedLines.mapIt(it.plainText) ==
      @["1 activity left unnamed (`--no-network`)"]
    check w.net.gets.len == 0
    check pending(w.st) == @[ActivityId(1)] # (not stored as "nothing")
    check nameAll(w.st, w.names).named == 1 # (a run that may use the network)
    check pending(w.st).len == 0
  test "offline uses the places already loaded":
    let w = world("offline-loaded")
    defer:
      w.st.close()
    w.st.addActivity("first", 1_000_000, [home, barnechea, home])
    check nameAll(w.st, w.names).named == 1
    let fetched = w.net.gets.len
    check fetched > 0
    w.st.addActivity("second", 2_000_000, [home, barnechea, home])
    var names = w.names
    names.dl.offline = true
    let r = nameAll(w.st, names)
    check r.named == 1 and r.left == 0
    check w.net.gets.len == fetched
  test "no network: the activities are left unnamed, said, and named by the next run":
    let (st, dir) = fresh("nonet")
    defer:
      st.close()
    st.addActivity("a", 1_000_000, [home, barnechea, home])
    var env = envOf(Net())
    env.fetcher.get = proc(url: string): FetchResult {.closure, raises: [].} =
      FetchResult(ok: false, message: "cannot reach download.geonames.org")
    let failed = nameAll(st, newNames(st, newDownloads(dir, env, silent())))
    check failed.unreached.len == 1 and "cannot reach" in failed.unreached[0]
    check failed.unnamedLines.len == 1 and
      "1 activity left unnamed: cannot get" in failed.unnamedLines[0].plainText
    check pending(st) == @[ActivityId(1)]
    let good = Net(chile: @[santiago, barrio].join("\n") & "\n")
    check nameAll(st, newNames(st, newDownloads(dir, envOf(good), silent()))).named == 1
    check pending(st).len == 0

suite "names: the time zone of an activity, from the places near its start":
  proc zoneWorld(name: string, zone: string): tuple[names: Names, st: Store, net: Net] =
    let net = Net(
      chile:
        @[
          gn(3871336, "Santiago", -33.45694, -70.64827, "P", "PPLC", 4837295, zone),
          gn(4, "Lo Barnechea", -33.35, -70.52, "P", "PPLX", 0, zone),
        ].join("\n") & "\n"
    )
    let (st, dir) = fresh(name)
    (newNames(st, newDownloads(dir, envOf(net), silent())), st, net)

  proc zoneOf(st: Store, id: int): (Option[string], Option[int]) =
    st.db.scalar(
      (Option[string], Option[int]),
      "select zone, zone_offset_s from activity where id = :id",
      id = id,
    )

  test "the zone, and its offset when the activity started; a file that agrees, to the quarter hour, is not said":
    let w = zoneWorld("zone", "America/Santiago")
    defer:
      w.st.close()
    w.st.addActivity("winter", 1_587_375_279, [home, barnechea]) # 2020-04-20, UTC-4
    w.st.addActivity("summer", 1_796_000_000, [home, barnechea]) # 2026-12, UTC-3
    w.st.db.execute("update activity_all set file_offset_s = -14430 where id = 1")
      # (the device's clock 30 s out)
    let r = nameAll(w.st, w.names)
    check r.zones == Zoned()
    check zoneOf(w.st, 1) == (some("America/Santiago"), some(-4 * 3600))
    check zoneOf(w.st, 2) == (some("America/Santiago"), some(-3 * 3600))
  test "a file that gives another zone is a clash, and the places' zone is kept":
    let w = zoneWorld("clash", "America/Santiago")
    defer:
      w.st.close()
    w.st.addActivity("may", 1_589_190_356, [home, barnechea]) # 2020-05-11
    w.st.db.execute("update activity_all set file_offset_s = -18030 where id = 1")
    let r = nameAll(w.st, w.names)
    check r.zones.clashes.len == 1
    let c = r.zones.clashes[0]
    check c.file == -18030 and c.places == -4 * 3600 and c.zone == "America/Santiago"
    check c.where == "may" or c.where.startsWith("the activity of 2020-05-11")
    check zoneOf(w.st, 1)[1] == some(-4 * 3600)
    check offsetText(c.file) == "UTC-5:00:30" and offsetText(c.places) == "UTC-4" and
      offsetText(19800) == "UTC+5:30" and offsetText(0) == "UTC"
  test "clashes with the same offsets and zone are said in one line, with their days":
    let utc = utc()
    func clash(where: string, start: int64, file: int): ZoneClash =
      ZoneClash(
        where: where,
        start: UnixTime(start),
        file: file,
        places: -3 * 3600,
        zone: "America/Santiago",
      )

    let texts = clashTexts(
      @[
        clash("a.fit", 1_600_000_000, -14430), # 2020-09-13
        clash("b.fit", 1_610_000_000, -10800 - 3600 * 2),
        clash("c.fit", 1_605_000_000, -14430), # 2020-11-10
        clash("d.fit", 1_590_000_000, -14430), # 2020-05-20
      ],
      utc,
    )
    check texts ==
      @[
        "3 activities of 2020-05-20..2020-11-10: their files give UTC-4:00:30, the places near their start America/Santiago (UTC-3): UTC-3 is used",
        "b.fit  the file gives UTC-5, the places near its start America/Santiago (UTC-3): UTC-3 is used",
      ]

  test "a zone whose rules are not had: the zone is kept, its offset is not known, and it is said once":
    let w = zoneWorld("norules", "Europe/Paris")
    defer:
      w.st.close()
    w.st.addActivity("a", 1_589_190_356, [home, barnechea])
    w.st.addActivity("b", 1_589_290_356, [home, barnechea])
    let r = nameAll(w.st, w.names)
    check r.zones.noRules == @["Europe/Paris"]
    check zoneOf(w.st, 1) == (some("Europe/Paris"), none(int))
  test "an activity with no positions has no zone, and is not counted as one that lacks it":
    let w = zoneWorld("nogps", "America/Santiago")
    defer:
      w.st.close()
    w.st.addActivity("indoors", 1_589_190_356, [])
    check nameAll(w.st, w.names).zones == Zoned()
    check zoneOf(w.st, 1) == (none(string), none(int)) # (null, not "")
