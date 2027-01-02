## The heart rate and the impulse of a ride, as values of the subject `activities` (`subject/values`).  The average
## heart rate and the highest are worked out from the readings as the zones are (`impulses.heartRuns`: while the ride
## was active, the faults of the sensor ignored), by the SQL functions `heart_rate_bpm(activity_id)` and
## `max_heart_rate_bpm(activity_id)` (`db/functions`: remembered while the connection is open, not stored).  The impulse
## is by the first selected impulse (`impulses.rideImpulseSql`), from the lumps stored, which the task `impulses` works
## out first (it writes `impulse_lump`, which the value reads).

import std/options
import ../../../core/[errors, extension, ids, markup]
import ../../resource/db/[functions, sqltext, statement]
import ../../registry/subject/values
import ./[calc, impulses]

{.push raises: [].}

proc figures(
    db: DbConn, id: int64
): Option[tuple[average: float, highest: int]] {.raises: [StoreError].} =
  heartFigures(heartRuns(db, ActivityId(id)).runs)

proc averageFigure(
    db: DbConn, id: int64
): Option[float] {.nimcall, raises: [StoreError].} =
  let f = figures(db, id)
  if f.isSome:
    some(f.get.average)
  else:
    none(float)

proc highestFigure(
    db: DbConn, id: int64
): Option[float] {.nimcall, raises: [StoreError].} =
  let f = figures(db, id)
  if f.isSome:
    some(float(f.get.highest))
  else:
    none(float)

func heartRateValue(): Value =
  Value(
    subject: "activities",
    name: "heart-rate",
    tables: @["activity", "ride_break", "series"],
    quantity: quHeartRate,
    descending: true,
    help: ~"average heart rate",
    first: ~"the highest first",
    total: toNone,
    shown: false,
    sql: sqlOf("heart_rate_bpm(a.id)"),
  )

func maxHeartRateValue(): Value =
  Value(
    subject: "activities",
    name: "max-heart-rate",
    tables: @["activity", "ride_break", "series"],
    quantity: quHeartRate,
    descending: true,
    help: ~"highest heart rate",
    first: ~"the highest first",
    total: toMax,
    shown: false,
    sql: sqlOf("max_heart_rate_bpm(a.id)"),
  )

func impulseValue(): Value =
  Value(
    subject: "activities",
    name: "impulse",
    tables: @["activity", "file", "impulse", "impulse_lump"],
    quantity: quCount,
    descending: true,
    help: ~"the impulse, by the first selected (see `nch impulses`)",
    first: ~"the greatest first",
    total: toSum,
    shown: false,
    sql:
      sqlOf(rideImpulseSql("(select user_id from file where id = a.file_id)", "a.id")),
  )

proc contributions*(): seq[Contribution] =
  ## The heart rate's functions and values, and the impulse's value.
  @[
    contribute(
      sqlFunctionPoint, SqlFunction(name: "heart_rate_bpm", figure: averageFigure)
    ),
    contribute(
      sqlFunctionPoint, SqlFunction(name: "max_heart_rate_bpm", figure: highestFigure)
    ),
    contribute(valuePoint, heartRateValue()),
    contribute(valuePoint, maxHeartRateValue()),
    contribute(valuePoint, impulseValue()),
  ]
