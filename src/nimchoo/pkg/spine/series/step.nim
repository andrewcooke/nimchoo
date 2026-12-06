## The series of an import: for each reading (the `readings` package), its values, one a second at most, kept as a row of
## `series` when there is any; the positions are those left by the cleaning.  A value that is not a reading at all
## (`readings.validValues`, or no number) is dropped, with a warning.  (The importer calls `write` for each activity,
## inside the transaction that imports it.)

import std/[math, strformat]
import ../../../core/[errors, ids]
import ../../library/readings/readings
import ../../library/ride/[coord, recording]
import ../../library/time/time
import ../../library/ui/units
import ../../library/warnings/warnings
import ../../resource/db/statement
import ../importer/steps
import ./arrays

{.push raises: [].}

func readingsOf*(
    samples: Samples, rd: ScalarReading
): tuple[times: seq[UnixTime], values: seq[float], dropped: int] =
  ## The values of the reading that are readings, in time order, and how many were not.
  for x in samples[rd]:
    # (a NaN must not reach a comparison that is taken as an answer)
    if x.v.classify in {fcNan, fcInf, fcNegInf} or x.v notin validValues[rd]:
      inc result.dropped
    else:
      result.times.add x.t
      result.values.add x.v

proc insert(
    db: DbConn, activityId: ActivityId, rd: Reading, a: Arrays
) {.raises: [StoreError].} =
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

proc write(
    db: DbConn, activityId: ActivityId, input: StepInput, warnings: var seq[Warning]
): int {.nimcall, raises: [StoreError].} =
  for rd in ScalarReading:
    let (times, values, dropped) = readingsOf(input.samples, rd)
    if dropped > 0:
      let
        n = counted(dropped, "value", "values")
        valid = validValues[rd]
      warnings.add wkBadReading,
        0, fmt"{rd.title}: {n} not from {valid.a:g} to {valid.b:g} {rd.unit} (dropped)"
    if times.len > 0:
      insert(db, activityId, rd, pack(times, values))
      result += times.len
  if input.coords.len > 0:
    var times: seq[UnixTime]
    var values: seq[float]
    for c in input.coords:
      times.add c.t
      values.add c.lat
      values.add c.lon
    insert(db, activityId, rdPosition, pack(times, values, 2))
    result += times.len

let seriesStep* = ImportStep(label: "reading", labels: "readings", write: write)
