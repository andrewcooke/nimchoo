## The impulse of the selected activities, by the first selected impulse (by name), for the calendar's shade
## (`calendar/shades`).  What is lacking is worked out first (the task `impulses`, which writes `impulse_lump`).

import std/strformat
import ../../../core/[errors, extension, line, markup]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../view/calendar/frames
import ./[calc, impulses, models]

{.push raises: [].}

const selectionImpulseTables =
  impulseTables &
  @["activity_selection"] ## what the impulse of the selected activities reads

proc selectedImpulses*(
    st: Session
): tuple[by: string, lumps: seq[Lump], warnings: seq[Line]] {.raises: [StoreError].} =
  ## The impulse of each of the selected activities' stretches, in time order, and the name of the impulse they are by:
  ## the first selected; if none is, a warning.
  let chosen = load(st.db, st.userId, Impulse, selectedOnes())
  if chosen.len == 0:
    result.warnings = @[
      ~"no impulse is selected, so there is none to show (see `nch impulses --select`)"
    ]
    return
  result.by = chosen[0].name
  result.lumps = st.db.query(
    Lump,
    sqlOf(
      "select l.centre_epoch, l.value_per_10s from impulse_lump l where l.impulse_id = :impulse and l.value_per_10s > 0 and l.activity_id in "
    )
      .with("impulse", chosen[0].id) & selectedSql(st.userId) &
      sqlOf(" order by l.centre_epoch"),
  )

proc makeImpulseShade(
    st: Session, intervals: seq[Interval]
): ShadeData {.raises: [StoreError].} =
  ## The impulse in each interval (the intervals are in time order, the impulses too).
  let got = selectedImpulses(st)
  result.warnings = got.warnings
  if got.warnings.len > 0:
    return
  result.label = fmt"impulse of the selected activities, by {got.by}"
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
        summary: ~"the impulse of the selected activities each day, by the first selected impulse (see `nch impulses`)",
        kind: skDaily,
        tables: selectionImpulseTables,
        make: makeImpulseShade,
      ),
    )
  ]
