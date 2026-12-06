## The impulse of the selected activities, worked out with the first selected model (by name: the author's choice,
## 2026-11-23), for the views of the activities: a frame of the plot (`plot/frames`, bars a day) and a shade of the
## calendar (`calendar/shades`).  It follows the activity selection, not the model's tags.  The impulses that are lacking
## are worked out first (`prepare`: `ensureFirst`).

import std/[algorithm, options, strformat, tables]
import ../../../core/[errors, extension, line]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/subjects
import ../../view/calendar/frames as calendar
import ../../view/plot/frames as plot
import ./[calc, curve, impulses]

{.push raises: [].}

const selectionImpulseTables =
  impulseTables &
  @["activity_selection"] ## what the impulse of the selected activities reads

proc selectedImpulses*(
    st: Session
): tuple[model: Option[Model], lumps: seq[Lump], warnings: seq[Line]] {.
    raises: [StoreError]
.} =
  ## The impulses of the selected activities, worked out with the first selected model, in time order; no model, and a
  ## warning, if none is selected.
  let got = firstModel(st, "impulse")
  result.warnings = got.warnings
  if got.model.isNone:
    return
  let m = got.model.get
  result.model = some(m)
  result.lumps = st.db.query(
    Lump,
    sqlOf(
      """select i.centre_epoch, i.value_per_10s from impulse i
          where i.model_id = :model and i.value_per_10s > 0 and i.activity_id in """
    )
      .with("model", m.id) & selectedSql(st.userId) & " order by i.centre_epoch",
  )

proc makeImpulse(
    st: Session, period: Period
): PlotData {.nimcall, raises: [StoreError].} =
  ## The impulse of each day, a bar a day.
  let got = selectedImpulses(st)
  result.warnings = got.warnings
  if got.model.isNone:
    return
  var byDay: Table[int64, float] # the start of the day -> the sum of its impulses
  for (t, v) in got.lumps:
    let day = dayStart(civilOf(t, period.zone), period.zone)
    byDay.mgetOrPut(day, 0.0) += v
  var s = Series(name: got.model.get.name)
  for d, v in byDay.pairs:
    if period.inPeriod(d):
      s.points.add (d, v)
  s.points.sort()
  result.series.add s

proc makeImpulseShade(
    st: Session, intervals: seq[Interval]
): ShadeData {.nimcall, raises: [StoreError].} =
  ## The impulse in each interval (the intervals are in time order, the impulses too).
  let got = selectedImpulses(st)
  if got.model.isNone:
    result.warnings = got.warnings
    return
  result.label = fmt"impulse of the selected activities, by {got.model.get.name}"
  result.values = newSeq[float](intervals.len)
  var k = 0
  for (t, v) in got.lumps:
    while k < intervals.len and intervals[k].t1 <= t:
      inc k
    if k < intervals.len and t >= intervals[k].t0:
      result.values[k] += v

proc contributions*(): seq[Contribution] =
  ## The impulse of the selected activities, offered to the plot of the activities as a frame and to the calendar as a
  ## shade.
  const summary =
    "the impulse of the selected activities each day, by the first selected model"
  @[
    contribute(
      plotFramePoint,
      PlotFrame(
        subject: "activities",
        name: "impulse",
        summary: summary,
        shown: true,
        readsSelection: true,
        tables: selectionImpulseTables,
        prepare: some(Prepare(ensureFirst)),
        unit: "impulse per day",
        mark: mkBar,
        axis: axDays,
        make: makeImpulse,
      ),
    ),
    contribute(
      calendarShadePoint,
      CalendarShade(
        name: "impulse",
        summary: summary,
        kind: skDaily,
        tables: selectionImpulseTables,
        prepare: some(Prepare(ensureFirst)),
        make: makeImpulseShade,
      ),
    ),
  ]
