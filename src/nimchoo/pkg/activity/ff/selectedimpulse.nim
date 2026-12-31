## The impulse of the selected activities, worked out with the first selected model (by name, as the author chose), for
## the calendar's shade (`calendar/shades`).  Of the selected activities, those the model counts
## (`impulses.countedSql`), as everywhere a ride's impulse is shown.  The impulses that are lacking are worked out first
## (the task `impulses`, which writes `impulse`).

import std/[options, strformat]
import ../../../core/[errors, extension, line, markup]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../view/calendar/frames
import ./[calc, impulses]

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
      "select i.centre_epoch, i.value_per_10s from " & countedSql(":model") &
        " and i.value_per_10s > 0 and ia.id in "
    )
      .with("model", m.id) & selectedSql(st.userId) & " order by i.centre_epoch",
  )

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
  ## The impulse of the selected activities, offered to the calendar as a shade.
  @[
    contribute(
      calendarShadePoint,
      CalendarShade(
        name: "impulse",
        summary: ~"the impulse of the selected activities each day, by the first selected model",
        kind: skDaily,
        tables: selectionImpulseTables,
        make: makeImpulseShade,
      ),
    )
  ]
