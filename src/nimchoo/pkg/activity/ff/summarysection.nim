## The impulse of a ride, as a section of the summary of an activity (`summary/sections`): the headline is the first
## selected model's (the ride's impulse, and its fitness, fatigue and form after it, with what the ride changed), then a
## table with a row for every model, by name (the selected in the selection's colour): the impulse, and the
## curves after the ride.  A model that does not count the ride (its tags) has no impulse, but its curves still are what
## they were then.  Nothing for a ride with no impulse in any model (no heart rate).  What is lacking is worked out first
## (the task `impulses`, which writes `impulse`: `upkeep/tasks`).

import std/[math, options, sequtils]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/ui/[units, vocabulary]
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

func headline(r: Row): Piece =
  var figures = @[~"impulse {r.impulse.map(number).get(notRecorded)}"]
  for which in Which:
    let after = number(r.after[which])
    let changed = change(r.after[which] - r.before[which])
    figures.add ~"{which} {after} " & note(plain(changed))
  var all = figures[0]
  for f in figures[1 ..^ 1]:
    all.add plain(", ") & f
  headline("ff", all)

func pieces(rows: seq[Row], first: int): seq[Piece] =
  ## The headline, the row `first`'s (the first selected model's), then the table.
  var models = grid(headings)
  for r in rows:
    var cells = @[plain(r.model), plain(r.impulse.map(number).get(notRecorded))]
    for which in Which:
      cells.add plain(number(r.after[which]))
    models.rows.add row(cells, selectedIf(r.selected))
  @[headline(rows[first]), piece(models)]

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let (startT, endT) = st.db
    .queryOne(
      tuple[startT, endT: int64],
      "select start_epoch, end_epoch from activity where id = :id",
      id = id,
    )
    .get((0'i64, 0'i64))
  let selected = selectedModels(st.db, st.userId).mapIt(it.id)
  let models = loadModels(st.db)
  var rows: seq[Row]
  var any = false
  for m in models:
    let lumps = userLumps(st.db, st.userId, m)
    var r =
      Row(model: m.name, selected: m.id in selected, impulse: rideImpulse(st.db, id, m))
    any = any or r.impulse.isSome
    for which in Which:
      let v = scaledCurve(m, lumps, which, @[startT - 1, endT])
      r.before[which] = v[0]
      r.after[which] = v[1]
    rows.add r
  if not any:
    return @[]
  let first = (if selected.len > 0: models.mapIt(it.id).find(selected[0])
  else: 0)
  pieces(rows, first)

proc contribution*(): Contribution =
  ## The impulse of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "ff",
      tables: @[
        "activity", "file", "tagged", "impulse", "ff_model", "ff_model_pattern",
        "model_selection",
      ],
      summary: ~"the ride's impulse, and the fitness, fatigue and form after it, of every model",
      read: read,
    ),
  )
