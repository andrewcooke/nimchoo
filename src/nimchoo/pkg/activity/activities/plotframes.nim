## The frame of the activities on a plot (`plot/frames`): the impulse of the selected activities each day, worked out with
## the first selected model (by name: the author's choice, 2026-11-23), as bars.  It follows the activity selection, not the
## model's tags.  The impulses that are lacking are worked out first (`prepare`: `ff.ensureFirst`).

import std/[algorithm, options, tables]
import ../../../core/[errors, extension, line]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../ff/[calc, curve, impulses]
import ../../view/plot/frames
import ../../registry/subject/subjects
import ../../spine/user/session

{.push raises: [].}

const selectionImpulseTables* =
  impulseTables &
  @["activity_selection"] ## what the impulse of the selected activities reads

proc selectedImpulses*(
    st: Session
): tuple[model: Option[Model], lumps: seq[Lump], warnings: seq[Line]] {.
    raises: [StoreError]
.} =
  ## The impulses of the selected activities, worked out with the first selected model, in time order; no model, and a
  ## warning, if none is selected.  (The plot's frame and the calendar's shade, whose `prepare` works out those lacking:
  ## `ensureFirst`.)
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

proc contributions*(): seq[Contribution] =
  ## The frame of the activities, offered to the plot.
  @[
    contribute(
      plotFramePoint,
      PlotFrame(
        subject: "activities",
        name: "impulse",
        summary:
          "the impulse of the selected activities each day, by the first selected model",
        shown: true,
        readsSelection: true,
        tables: selectionImpulseTables,
        prepare: some(Prepare(ensureFirst)),
        unit: "impulse per day",
        mark: mkBar,
        axis: axDays,
        make: makeImpulse,
      ),
    )
  ]
