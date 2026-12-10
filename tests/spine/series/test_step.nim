import std/[options, os, unittest]
import nimchoo/core/[errors, ids]
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/ride/recording
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/spine/importer/[importer, steps]
import nimchoo/pkg/spine/series/[step, stored]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, choochoo, fitbuilder, shims]

const
  profilePath = sdkProfile
  ride = testSource / "personal/2018-08-27-rec.fit"
  everything = testSource / "python-fitparse/Edge810-Vector-2013-08-16-15-35-10.fit"
    # an Edge 810 with Vector pedals: every reading
  base = 900_000_000

let p = loadProfile(profilePath)
let dir = getTempDir() / "nch-test-series"

proc openDb(name: string): Session =
  createDir(dir)
  let path = dir / name & ".db"
  removeFile(path)
  openSession(path, allFragments, access = allAccess, extensions = extensions)

proc imp(s: Session, data: seq[byte], ws: var seq[Warning]): ImportResult =
  s.importFile(p, "x.fit", data, ws, @[seriesStep])

# records at base, base+1, base+2 (heart rate 100, none = 255 (invalid), 0), base+3 twice (last wins: 120, 130);
# the third has a position, the rest do not
proc rec(t: int, hr: int): seq[byte] =
  b(0) & le32(t) & b(hr)

let hand = fitFile(
  defn(0, 20, @[(253, 4, uint32T), (3, 1, uint8T)]) & rec(base, 100) & rec(
    base + 1, 255
  ) & rec(base + 2, 0) & rec(base + 3, 120) & rec(base + 3, 130) &
    defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)]) & b(1) &
    le32(base + 3) & le32(base) & b(2)
)

func samples(rd: Reading, values: seq[(int, float)]): Samples =
  for (t, v) in values:
    result[rd].add Sample(t: UnixTime(t), v: v)

suite "series: the readings of an activity":
  test "in order; outside 1 to 254 is no heart rate, and is counted; a value is kept as it was read":
    let ss =
      samples(rdHeartRate, @[(1, 60.0), (2, 0.0), (3, 61.6), (4, 300.0), (5, 254.0)])
    let r = readingsOf(ss, rdHeartRate)
    check r.times == @[UnixTime(1), UnixTime(3), UnixTime(5)]
    check r.values == @[60.0, 61.6, 254.0]
    check r.dropped == 2
    check readingsOf(default(Samples), rdHeartRate).times.len == 0

  test "a value that is no number, or no reading, is dropped and counted":
    let ss = samples(rdTemperature, @[(1, -5.0), (2, NaN), (3, 101.0), (4, 30.0)])
    let r = readingsOf(ss, rdTemperature)
    check r.values == @[-5.0, 30.0]
    check r.dropped == 2
    check readingsOf(samples(rdCadence, @[(1, 0.0)]), rdCadence).times.len == 1
      # (a cadence of zero is a reading)

suite "series: import":
  test "a hand-built file: invalid and zero heart rates are dropped (the zero with a warning), the last of a second kept":
    let s = openDb("hand")
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.imp(hand, ws)
    check r.activities == 1
    check r.extras.len == 1 and r.extras[0].n == 2
    check r.warnings.len == 1 and r.warnings[0].kind == wkBadReading
    check r.warnings[0].msg == "heart rate: 1 value not from 1 to 254 bpm (dropped)"
    s.db.materialise()
    check s.db.scalar(
      string,
      "select group_concat((t - 1531065600) || ':' || bpm) from (select * from heartrate order by t)",
    ) == "0:100,3:130"

  test "a real ride: a heart rate for each coordinate, and the device's speed and distance":
    let s = openDb("ride")
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.importFile(p, "ride.fit", readBytes(ride), ws, @[seriesStep])
    check r.coords == 2099
    s.db.materialise()
    check s.db.scalar(int, "select count(*) from heartrate") == 2099
    check s.db.scalar(string, "select min(bpm) || '-' || max(bpm) from heartrate") ==
      "84-156"
    check s.db.scalar(
      string,
      "select group_concat(reading) from (select reading from series order by 1)",
    ) == "distance,heart_rate,position,speed"
      # (no altitude: this device did not record it)
    check r.extras[0].n == s.db.scalar(int, "select count(*) from readings") + r.coords
      # (and a position each)
    # they lie in the activity's time range
    check s.db.scalar(
      int,
      """select count(*) from readings h join activity a on a.id = h.activity_id
      where h.t < a.start_epoch or h.t > a.end_epoch + 1""",
    ) == 0

  test "a file with every reading has a row for each, read back in the reading's unit":
    let s = openDb("everything")
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(p, "all.fit", readBytes(everything), ws, @[seriesStep])
    check s.db.scalar(int, "select count(*) from series") == Reading.high.ord + 1
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    let d = readSeries(s.db, id, rdDistance)
    check d.len > 0 and d[^1][1] > 1000.0 # metres, not centimetres
    for i in 1 ..< d.len:
      check d[i][1] >= d[i - 1][1] # the distance never goes back
    s.db.materialise()
    check s.db.scalar(float, "select max(value) from readings where reading = 'speed'") <
      30.0 # m/s

  test "the stored rows, unpacked, are the readings the step made":
    let s = openDb("series")
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(p, "ride.fit", readBytes(ride), ws, @[seriesStep])
    let id = ActivityId(s.db.scalar(int64, "select id from activity"))
    s.db.materialise()
    let rows =
      s.db.query(tuple[t, bpm: int64], "select t, bpm from heartrate order by t")
    let decoded = readSeries(s.db, id, rdHeartRate)
    check decoded.len == rows.len and rows.len == 2099
    for i in 0 ..< rows.len:
      check int64(decoded[i][0]) == rows[i].t and decoded[i][1] == float(rows[i].bpm)
    check readSeries(s.db, id, rdPower).len == 0 # (a reading it does not have)
    check readPositions(s.db, id).len == 2099

  test "without the step nothing is written; the table is empty":
    let s = openDb("nostep")
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.importFile(p, "ride.fit", readBytes(ride), ws, steps = @[])
    check r.extras.len == 0
    check s.db.scalar(int, "select count(*) from series") == 0

  test "a file with no readings writes none":
    let s = openDb("none")
    defer:
      s.close()
    let noHr = fitFile(
      defn(1, 18, @[(253, 4, uint32T), (2, 4, uint32T), (5, 1, enumT)]) & b(1) &
        le32(base + 3) & le32(base) & b(2)
    )
    var ws: seq[Warning]
    check s.imp(noHr, ws).extras[0].n == 0

  test "readings go with the activity: deleting it deletes them":
    let s = openDb("cascade")
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.imp(hand, ws)
    s.db.execute("delete from activity_all")
    check s.db.scalar(int, "select count(*) from series") == 0
