## Test data written the way the import writes it: the series of an activity (its positions, its altitude, its other
## readings) as arrays.

import std/[math, options, tables]
import nimchoo/core/ids
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/coord
import nimchoo/pkg/spine/series/[arrays, stored]

proc putArrays(db: DbConn, activityId: int64, rd: Reading, a: Arrays) =
  let st = prepareStmt(
    db,
    "insert into series(activity_id, reading, start_epoch, n_readings, gaps_s, values_f64) values (?, ?, ?, ?, ?, ?)",
  )
  st.bindInt(1, activityId)
  st.bindText(2, rd.name)
  st.bindInt(3, int64(a.start))
  st.bindInt(4, a.count)
  st.bindBlob(5, a.gaps)
  st.bindBlob(6, a.values)
  st.run()

proc putSeries*(
    db: DbConn, activityId: int64, rd: ScalarReading, rows: seq[(UnixTime, float)]
) =
  ## The `series` row of an activity's reading (none if there are no readings).
  if rows.len == 0:
    return
  var times: seq[UnixTime]
  var values: seq[float]
  for (t, v) in rows:
    times.add t
    values.add v
  putArrays(db, activityId, rd, pack(times, values))

proc putTrack*(
    db: DbConn, activityId: int64, coords: seq[Coord], alts: seq[Option[float]] = @[]
) =
  ## The positions of an activity (none if there are none), and the device's altitude at those of them that have one in
  ## `alts` (given for each position, or not at all).
  if coords.len == 0:
    return
  var times: seq[UnixTime]
  var values: seq[float]
  for c in coords:
    times.add c.t
    values.add c.lat
    values.add c.lon
  putArrays(db, activityId, rdPosition, pack(times, values, 2))
  var heights: seq[(UnixTime, float)]
  for i, a in alts:
    if a.isSome:
      heights.add (coords[i].t, a.get)
  putSeries(db, activityId, rdAltitude, heights)

proc putHeart*(db: DbConn, activityId: int64, rows: seq[(UnixTime, int)]) =
  ## The heart rate of an activity (none if there are no readings).
  var values: seq[(UnixTime, float)]
  for (t, bpm) in rows:
    values.add (t, float(bpm))
  putSeries(db, activityId, rdHeartRate, values)

proc materialise*(db: DbConn) =
  ## Temporary tables `coords` (each position, with the device's altitude at its second), `heartrate` and `readings` (every
  ## reading that is one number) with the rows the arrays hold, so that a test can ask SQL about them (the program never
  ## does: it reads the arrays).
  db.execute("drop table if exists temp.coords")
  db.execute("drop table if exists temp.heartrate")
  db.execute("drop table if exists temp.readings")
  db.execute(
    "create temp table coords(activity_id integer, t integer, lon real, lat real, alt real)"
  )
  db.execute("create temp table heartrate(activity_id integer, t integer, bpm integer)")
  db.execute(
    "create temp table readings(activity_id integer, reading text, t integer, value real)"
  )
  for id in db.query(
    int64, "select activity_id from series where reading = 'position' order by 1"
  ):
    var alt: Table[int64, float]
    for (t, v) in readSeries(db, ActivityId(id), rdAltitude):
      alt[int64(t)] = v
    for c in readPositions(db, ActivityId(id)):
      let a =
        if int64(c.t) in alt:
          some(alt.getOrDefault(int64(c.t)))
        else:
          none(float)
      db.execute(
        "insert into temp.coords values (:id, :t, :lon, :lat, :alt)",
        id = id,
        t = int64(c.t),
        lon = c.lon,
        lat = c.lat,
        alt = a,
      )
  for id in db.query(int64, "select distinct activity_id from series order by 1"):
    for rd in ScalarReading:
      for (t, v) in readSeries(db, ActivityId(id), rd):
        db.execute(
          "insert into temp.readings values (:id, :name, :t, :v)",
          id = id,
          name = rd.name,
          t = int64(t),
          v = v,
        )
        if rd == rdHeartRate:
          db.execute(
            "insert into temp.heartrate values (:id, :t, :bpm)",
            id = id,
            t = int64(t),
            bpm = int64(round(v)),
          )
