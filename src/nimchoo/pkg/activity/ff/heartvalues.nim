## The heart rate and the impulse of a ride, as values of the subject `activities` (`subject/values`).  The average heart
## rate and the highest are worked out from the readings as the zones are (`calc.heartFigures`: readings above the
## ceiling ignored when the user has an FTHR, a gap longer than the default model's counting for nothing), by the SQL
## functions `heart_rate_bpm(activity_id)` and `max_heart_rate_bpm(activity_id)` (`db/functions`: remembered while the
## connection is open, not stored).  The impulse is the first selected model's (as the plot's frame and the calendar's
## shade), from the impulses stored, which the task `impulses` works out first (`needs`); none if no model is selected or
## it does not count the ride.

import std/options
import ../../../core/[errors, extension, ids, markup]
import ../../resource/db/[functions, sqltext, statement]
import ../../spine/user/profile
import ../../registry/subject/values
import ./[calc, impulses, models]

{.push raises: [].}

proc figures(
    db: DbConn, id: int64
): Option[tuple[average: float, highest: int]] {.raises: [StoreError].} =
  let user = db.scalar(
    int64,
    "select f.user_id from activity a join file f on f.id = a.file_id where a.id = :id",
    id = id,
  )
  let fthr = fthrOf(db, UserId(user))
  let all = readings(db, ActivityId(id))
  let kept = (if fthr.isSome: withinCeiling(all, fthr.get).kept else: all)
  heartFigures(kept, defaultModel().maxGapS)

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
    quantity: quCount,
    descending: true,
    help: ~"the impulse, by the first selected model (see `nch ff`)",
    first: ~"the greatest first",
    total: toSum,
    shown: false,
    sql: sqlOf(
      "(select sum(i.value_per_10s) from impulse i where i.activity_id = a.id and i.model_id = " &
        "(select m.id from ff_model m join model_selection s on s.model_id = m.id " &
        "where s.user_id = (select user_id from file where id = a.file_id)" & order &
        " limit 1) and " & countsSql("i.model_id") & ")"
    ),
    needs: @["impulses"],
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
