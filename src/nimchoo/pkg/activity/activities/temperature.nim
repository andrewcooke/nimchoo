## The temperature of a ride while it was active (its riding less the breaks of `stretch.timeBreaks`, as the active time
## leaves them out): the average over that time, each reading holding until the next (but no longer than `heldS`: a
## gap in the readings is not a temperature), and the lowest and highest readings in it.  From the device's readings
## (`series`), as recorded: a sensor in the sun or against the rider reads high.

import std/options
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../library/ride/stretch
import ../../library/time/time
import ../../resource/db/statement
import ../../spine/importer/riding
import ../../spine/series/stored

{.push raises: [].}

const heldS* = 60
  ## a reading holds for this long at most (devices record the temperature every few seconds, or when it changes)

type Temperature* = object ## of a ride while active, in °C
  average*, lowest*, highest*: float

func activeOverlap(t0, t1: int64, riding: Span, breaks: seq[Break]): int64 =
  ## How much of `t0 ..< t1` (seconds) is in the riding and in none of its breaks that leave time out.
  let a = max(t0, int64(riding.startT))
  let b = min(t1, int64(riding.endT))
  if b <= a:
    return 0
  result = b - a
  for k in breaks:
    if k.kind in timeBreaks:
      result -= max(0'i64, min(b, int64(k.endT)) - max(a, int64(k.startT)))

func temperatureOf*(
    readings: openArray[(UnixTime, float)], riding: Span, breaks: seq[Break]
): Option[Temperature] =
  ## The temperature over the active time from the readings (time order); none if no reading falls in it.
  var weighted, total = 0.0
  var t: Temperature
  for k, (at, c) in readings:
    let t0 = int64(at)
    let t1 =
      if k < readings.high:
        min(int64(readings[k + 1][0]), t0 + heldS)
      else:
        t0 + heldS
    let held = activeOverlap(t0, t1, riding, breaks)
    if held <= 0:
      continue
    if total == 0:
      t.lowest = c
      t.highest = c
    else:
      t.lowest = min(t.lowest, c)
      t.highest = max(t.highest, c)
    weighted += c * float(held)
    total += float(held)
  if total > 0:
    t.average = weighted / total
    result = some(t)

proc readTemperature*(
    db: DbConn, id: ActivityId
): Option[Temperature] {.raises: [StoreError].} =
  ## The activity's temperature while active; none if it has no readings of it then.
  let readings = readSeries(db, id, rdTemperature)
  if readings.len == 0:
    return
  let (riding, breaks) = readBreaks(db, id)
  temperatureOf(readings, riding, breaks)
