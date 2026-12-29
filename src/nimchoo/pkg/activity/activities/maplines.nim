## The values of a ride along its distance, offered to the plots of the map (`map/lines`): its readings as the plot of
## an activity draws them (`activityframes`: as believed, in the same units), and the time since it started, stops
## included (`elapsed`), which compares two rides from any place on.  Its running distance is what they are along.

import ../../../core/[errors, extension, ids, markup]
import ../../library/readings/readings
import ../../spine/user/session
import ../../view/map/lines
import ./activityframes

{.push raises: [].}

const readTables = @["activity", "ride_break", "series"]

template lineMaker(ch: Recorded): MakeLine =
  proc(st: Session, thing: int64): seq[LinePoint] {.nimcall, raises: [StoreError].} =
    readingPoints(st, ActivityId(thing), ch)

proc cadence(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  ## Of anything not on foot, in rpm.
  if not isOnFoot(st, ActivityId(thing)):
    result = readingPoints(st, ActivityId(thing), rdCadence)

proc steps(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  ## The steps a minute of anything on foot.
  if isOnFoot(st, ActivityId(thing)):
    result = stepPoints(st, ActivityId(thing))

proc elapsed(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  ## The seconds since the start, at each reading of the distance.
  let along = readingPoints(st, ActivityId(thing), rdDistance)
  for (t, _) in along:
    result.add (t, float(t - along[0].t))

proc makerOf(ch: Recorded): MakeLine =
  # (each its own proc: a {.nimcall.} proc cannot hold the reading)
  case ch
  of rdHeartRate:
    lineMaker(rdHeartRate)
  of rdCadence:
    cadence
  of rdTemperature:
    lineMaker(rdTemperature)
  of rdPower:
    lineMaker(rdPower)
  of rdSpeed:
    lineMaker(rdSpeed)
  of rdDistance:
    lineMaker(rdDistance)

proc contributions*(): seq[Contribution] =
  ## Each reading, and the time.
  for ch in Recorded:
    result.add contribute(
      mapLinePoint,
      MapLine(
        subject: "activities",
        name: frameName(ch),
        summary: ~"the {ch.title} of each activity",
        unit: shownAs(ch).unit,
        shown: ch == rdHeartRate,
        along: ch == rdDistance,
        tables: readTables & (if ch == rdCadence: @["tagged"] else: @[]),
        make: makerOf(ch),
      ),
    )
  result.add contribute(
    mapLinePoint,
    MapLine(
      subject: "activities",
      name: "steps",
      summary: ~"the steps a minute of each run or walk",
      unit: stepsUnit,
      tables: readTables & @["tagged"],
      make: steps,
    ),
  )
  result.add contribute(
    mapLinePoint,
    MapLine(
      subject: "activities",
      name: "elapsed",
      summary: ~"the time since each activity started, stops included",
      unit: "s",
      shown: true,
      tables: readTables,
      make: elapsed,
    ),
  )
