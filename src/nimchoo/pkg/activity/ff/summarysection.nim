## The impulse of a ride, as a section of the summary of an activity (`summary/sections`): the headline is the first
## selected model's (the ride's impulse, and its fitness, fatigue and form after it, with what the ride changed), then a
## table with a row for every model (the selected first, in their order, then the others by name): the impulse, and the
## curves after the ride.  A model that does not count the ride (its tags) has no impulse, but its curves still are what
## they were then.  Nothing for a ride with no impulse in any model (no heart rate).  What is lacking is worked out first
## (the task `impulses`: `needs`).  Two forms: the table, and the compact one for a narrow window.

import std/[math, options, sequtils]
import ../../../core/[errors, extension, line, markup]
import ../../library/ui/units
import ../../resource/db/statement
import ../../spine/user/session
import ../../view/summary/[blocks, sections]
import ./[calc, curve, impulses, models]

{.push raises: [].}

const headings = @["model", "impulse", "fitness", "fatigue", "form"]

type Row = object ## what the section shows of one model
  model: string
  selected: bool
  impulse: Option[float] ## none: the model does not count the ride
  before, after: array[Which, float]
    ## the curves just before the ride starts, and when it ends

func number(x: float): string =
  ## A value of a curve or an impulse: a whole number, with commas (`2,276`, `-523`).
  let n = int64(round(x))
  (if n < 0: "-" else: "") & count(abs(n))

func change(x: float): string =
  let n = int64(round(x))
  (if n < 0: "-" else: "+") & count(abs(n))

func headline(r: Row): Line =
  result = ~"<em impulse> {r.impulse.map(number).get(notRecorded)}:"
  for which in Which:
    let after = number(r.after[which])
    let changed = change(r.after[which] - r.before[which])
    result.add ~" {which} {after} <hide ({changed})>"
    if which != Which.high:
      result.add ~","

func lines(rows: seq[Row], compact: bool): seq[Line] =
  result.add headline(rows[0])
  if not compact:
    result.add headingsLine(headings)
  for r in rows:
    var cells = @[plain(r.model), plain(r.impulse.map(number).get(notRecorded))]
    for which in Which:
      cells.add plain(number(r.after[which]))
    result.add rowLine(cells, selected = r.selected, compact = compact)

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Form] {.nimcall, raises: [StoreError].} =
  let (startT, endT) = st.db
    .queryOne(
      tuple[startT, endT: int64],
      "select start_epoch, end_epoch from activity where id = :id",
      id = id,
    )
    .get((0'i64, 0'i64))
  let selected = selectedModels(st.db, st.userId)
  let models = selected & loadModels(st.db).filterIt(it.id notin selected.mapIt(it.id))
  var rows: seq[Row]
  var any = false
  for k, m in models:
    let lumps = userLumps(st.db, st.userId, m)
    var r =
      Row(model: m.name, selected: k < selected.len, impulse: rideImpulse(st.db, id, m))
    any = any or r.impulse.isSome
    for which in Which:
      let v = scaledCurve(m, lumps, which, @[startT - 1, endT])
      r.before[which] = v[0]
      r.after[which] = v[1]
    rows.add r
  if not any:
    return @[]
  @[lines(rows, false), lines(rows, true)]

proc contribution*(): Contribution =
  ## The impulse of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "impulse",
      summary:
        "the ride's impulse, and the fitness, fatigue and form after it, of every model (the selected first)",
      needs: @["impulses"],
      read: read,
    ),
  )
