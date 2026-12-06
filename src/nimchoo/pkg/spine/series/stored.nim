## The series of an activity as the database holds them: the rows of `series` (arrays.nim).  The positions also by
## stretch of riding (`readTrack`), for whoever analyses a ride's positions as a line (climbs, efforts) and so must not
## join the two sides of a break: a stretch is a line whose time is continuous.  (`Track` has no flat view of all the
## positions on purpose; whoever needs them all, for a place or a window of time, uses `readPositions`.)

import std/options
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../library/ride/coord
import ../../library/time/time
import ../../resource/db/[statement, store]
import ../importer/riding
import ./arrays

{.push raises: [].}

type Track* = seq[seq[Coord]]
  ## One list of positions, in time order, for each stretch of the activity that has any; the stretches are in time
  ## order too.

const
  headSql* =
    "select start_epoch, n_readings from series where activity_id = :activityId and reading = :reading"
  arraysSql* =
    "select gaps_s, values_f64 from series where activity_id = ? and reading = ?"

proc readArrays(
    db: DbConn, id: ActivityId, rd: Reading
): Option[tuple[times: seq[UnixTime], values: seq[float]]] {.raises: [StoreError].} =
  let head =
    db.query(tuple[start, n: int64], headSql, activityId = id, reading = rd.name)
  if head.len == 0:
    return
  let arrays = prepareStmt(db, arraysSql)
  arrays.bindInt(1, id)
  arrays.bindText(2, rd.name)
  if not arrays.nextRow():
    return
  some(
    unpack(
      Arrays(
        start: UnixTime(head[0].start),
        count: int(head[0].n),
        gaps: arrays.blobAt(0),
        values: arrays.blobAt(1),
      ),
      rd.width,
      rd.name,
    )
  )

proc readSeries*(
    db: DbConn, id: ActivityId, rd: ScalarReading
): seq[(UnixTime, float)] {.raises: [StoreError].} =
  ## (time, value in the reading's unit) in time order (none if the activity does not have the reading).
  let got = readArrays(db, id, rd)
  if got.isSome:
    for i, t in got.get.times:
      result.add (t, got.get.values[i])

proc readPositions*(db: DbConn, id: ActivityId): seq[Coord] {.raises: [StoreError].} =
  ## All the positions of an activity, in time order (none if it has none), without a speed.
  let got = readArrays(db, id, rdPosition)
  if got.isSome:
    for i, t in got.get.times:
      result.add Coord(t: t, lat: got.get.values[2 * i], lon: got.get.values[2 * i + 1])

proc readTrack*(db: DbConn, id: ActivityId): Track {.raises: [StoreError].} =
  ## The positions of an activity, by stretch.
  let all = readPositions(db, id)
  var at = 0 # the positions are in time order, the stretches too
  for g in readStretches(db, id):
    while at < all.len and all[at].t < g.startT:
      inc at
    var piece: seq[Coord]
    while at < all.len and all[at].t <= g.endT:
      piece.add all[at]
      inc at
    if piece.len > 0:
      result.add piece
