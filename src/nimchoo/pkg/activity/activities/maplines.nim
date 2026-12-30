## The values of a ride along its distance, offered to the plots of the map (`map/lines`): each of its readings
## (`Recorded`: one added there is drawn with no more code), and the time since it started, stops included (`elapsed`),
## which compares two rides from any place on.  Its running distance is what they are along.  The cadence of an activity
## on foot (a run, a walk) is given as steps a minute (`steps`), so that each line has one unit.

import std/strutils
import ../../../core/[errors, extension, ids, markup]
import ../../library/readings/[believed, readings]
import ../../library/ride/[coord, sport]
import ../../resource/db/[sqltext, statement]
import ../../spine/series/stored
import ../../spine/user/session
import ../tags/sport
import ../../view/map/lines

{.push raises: [].}

const readTables = @["activity", "ride_break", "series"]

type Recorded = range[rdHeartRate .. rdDistance]
  ## the readings offered as the device recorded them (the altitude is the blended one, by `altitude`)

func shownAs(ch: Recorded): tuple[unit: string, factor: float] =
  ## How a reading is drawn: the unit, and what its value (in the reading's own unit) is multiplied by to give it.
  case ch
  of rdSpeed:
    ("kmh", 3.6)
  of rdDistance:
    ("km", 0.001)
  of rdHeartRate, rdCadence, rdTemperature, rdPower:
    (ch.unit, 1.0)

proc isOnFoot(st: Session, id: ActivityId): bool {.raises: [StoreError].} =
  ## Whether the activity is on foot (its sport: `tags/sport`).
  let text = st.db.scalar(string, "select " & sportSql(":id"), id = id)
  parseSport(sportParts(text).sport) in onFoot

proc readingPoints(
    st: Session, id: ActivityId, ch: Recorded
): seq[LinePoint] {.raises: [StoreError].} =
  ## A reading of the activity, as believed (`readings/believed`: a heart rate stuck or a spike left out, as every
  ## figure leaves it out), in the unit it is drawn in; the distance is the ride's running distance, as the import
  ## stored it (`ride/finish.runningDistance`).
  let factor = shownAs(ch).factor
  for (t, v) in believed(ch, readSeries(st.db, id, ch)):
    result.add (int64(t), v * factor)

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
  ## The steps a minute of anything on foot, standing still included: twice what the device records (the FIT standard
  ## counts one foot's strides), with its doublings undone (`readings/believed`).
  let id = ActivityId(thing)
  if isOnFoot(st, id):
    for (t, v) in believed(rdCadence, readSeries(st.db, id, rdCadence), true):
      result.add (int64(t), v * 2.0)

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

proc path(
    st: Session, thing: int64
): seq[seq[Coord]] {.nimcall, raises: [StoreError].} =
  readTrack(st.db, ActivityId(thing))

proc contributions*(): seq[Contribution] =
  ## The distance and the positions, each reading, and the time.
  result.add contribute(
    mapLinePoint,
    MapLine(
      tables: readTables, name: "distance", kind: lnDistance, along: makerOf(rdDistance)
    ),
  )
  result.add contribute(
    mapLinePoint, MapLine(tables: readTables, name: pathName, kind: lnPath, path: path)
  )
  for ch in Recorded:
    if ch == rdDistance:
      continue
    result.add contribute(
      mapLinePoint,
      MapLine(
        tables: readTables & (if ch == rdCadence: @["tagged"] else: @[]),
        kind: lnValue,
        name: ch.name.replace("_", ""), # (one word: "heartrate")
        title: ch.title,
        summary: ~"the {ch.title} of each activity",
        unit: shownAs(ch).unit,
        shown: ch == rdHeartRate,
        make: makerOf(ch),
      ),
    )
  result.add contribute(
    mapLinePoint,
    MapLine(
      tables: readTables & @["tagged"],
      kind: lnValue,
      name: "steps",
      title: "steps",
      summary: ~"the steps a minute of each run or walk",
      unit: "steps/min",
      make: steps,
    ),
  )
  result.add contribute(
    mapLinePoint,
    MapLine(
      tables: readTables,
      kind: lnValue,
      name: timeName,
      title: "elapsed time",
      summary: ~"the time since each activity started, stops included (from the place, where they are compared at one)",
      unit: "s",
      shown: true,
      fromPlace: true,
      make: elapsed,
    ),
  )
