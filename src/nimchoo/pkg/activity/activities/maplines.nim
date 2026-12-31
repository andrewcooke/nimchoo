## The values of a ride along its distance, offered to the plots of the map (`map/values`): each of its readings
## (`Recorded`: one added there is drawn with no more code), and the time since it started, stops included (`elapsed`),
## which compares two rides from any place on.  Its running distance, as the import stored it
## (`ride/finish.runningDistance`), and its positions are where it went (`map/rides`).  The cadence of an activity
## on foot (a run, a walk) is given as steps a minute (`steps`), so that each line has one unit.

import std/strutils
import ../../../core/[errors, extension, ids, markup]
import ../../library/readings/[believed, readings]
import ../../library/ride/[coord, sport]
import ../../library/time/time
import ../../resource/db/[sqltext, statement]
import ../../spine/series/stored
import ../../spine/user/session
import ../tags/sport
import ../../view/map/lines

{.push raises: [].}

const readTables = @["activity", "ride_break", "series"]

type Recorded = range[rdHeartRate .. rdSpeed]
  ## the readings offered as the device recorded them (the altitude is the blended one, by `altitude`)

func shownAs(ch: Recorded): tuple[unit: string, factor: float] =
  ## How a reading is drawn: the unit, and what its value (in the reading's own unit) is multiplied by to give it.
  case ch
  of rdSpeed:
    ("kmh", 3.6)
  of rdHeartRate, rdCadence, rdTemperature, rdPower:
    (ch.unit, 1.0)

proc isOnFoot(st: Session, id: ActivityId): bool {.raises: [StoreError].} =
  ## Whether the activity is on foot (its sport: `tags/sport`).
  let text = st.db.scalar(string, "select " & sportSql(":id"), id = id)
  parseSport(sportParts(text).sport) in onFoot

proc readingPoints(
    st: Session, id: ActivityId, ch: Recorded
): seq[Sample] {.raises: [StoreError].} =
  ## A reading of the activity, as believed (`readings/believed`: a heart rate stuck or a spike left out, as every
  ## figure leaves it out), in the unit it is drawn in.
  let factor = shownAs(ch).factor
  for (t, v) in believed(ch, readSeries(st.db, id, ch)):
    result.add (t, v * factor)

proc steps(st: Session, id: ActivityId): seq[Sample] {.raises: [StoreError].} =
  ## The steps a minute of anything on foot, standing still included: twice what the device records (the FIT standard
  ## counts one foot's strides), with its doublings undone (`readings/believed`).
  if isOnFoot(st, id):
    for (t, v) in believed(rdCadence, readSeries(st.db, id, rdCadence), true):
      result.add (t, v * 2.0)

proc elapsed(st: Session, id: ActivityId): seq[Sample] {.raises: [StoreError].} =
  ## The seconds since the start, at each reading of the distance.
  let along = readSeries(st.db, id, rdDistance)
  for (t, _) in along:
    result.add (t, float(t - along[0].t))

func valueOf(ch: Recorded): MapValue =
  ## A reading, to plot; the cadence, of anything not on foot (`steps`).
  MapValue(
    tables: readTables & (if ch == rdCadence: @["tagged"] else: @[]),
    name: ch.name.replace("_", ""), # (one word: "heartrate")
    title: ch.title,
    summary: ~"the {ch.title} of each activity",
    unit: shownAs(ch).unit,
    shown: ch == rdHeartRate,
    make: proc(st: Session, thing: int64): seq[Sample] {.raises: [StoreError].} =
      let id = ActivityId(thing)
      if ch != rdCadence or not isOnFoot(st, id):
        result = readingPoints(st, id, ch)
    ,
  )

proc contributions*(): seq[Contribution] =
  ## Where the activities went, each reading, and the time.
  result.add contribute(
    mapRidesPoint,
    MapRides(
      tables: readTables,
      distance: proc(st: Session, thing: int64): seq[Sample] {.raises: [StoreError].} =
        readSeries(st.db, ActivityId(thing), rdDistance),
      path: proc(st: Session, thing: int64): seq[seq[Coord]] {.raises: [StoreError].} =
        readTrack(st.db, ActivityId(thing)),
    ),
  )
  for ch in Recorded:
    result.add contribute(mapValuePoint, valueOf(ch))
  result.add contribute(
    mapValuePoint,
    MapValue(
      tables: readTables & @["tagged"],
      name: "steps",
      title: "steps",
      summary: ~"the steps a minute of each run or walk",
      unit: "steps/min",
      make: proc(st: Session, thing: int64): seq[Sample] {.raises: [StoreError].} =
        steps(st, ActivityId(thing)),
    ),
  )
  result.add contribute(
    mapValuePoint,
    MapValue(
      tables: readTables,
      name: timeName,
      title: "elapsed time",
      summary: ~"the time since each activity started, stops included (from the place, where they are compared at one)",
      unit: "s",
      shown: true,
      fromPlace: true,
      make: proc(st: Session, thing: int64): seq[Sample] {.raises: [StoreError].} =
        elapsed(st, ActivityId(thing)),
    ),
  )
