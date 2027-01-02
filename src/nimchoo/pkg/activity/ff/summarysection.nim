## What a ride did to the models, as a section of the summary of an activity (`summary/sections`): the headline is the
## ride's impulse (by the first selected impulse) and each selected model after the ride, with what the ride changed;
## then a table with a row for every model, by name (the selected in the selection's colour): what the ride added to it
## (nothing, if its tags do not count the ride), its value after the ride, and the change.  Nothing for a ride with no
## impulse (no heart rate).  What is lacking is worked out first (the task `impulses`, which writes `impulse_lump`:
## `upkeep/tasks`).

import std/[math, options, strformat]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/statement
import ../../spine/user/session
import ../../view/summary/[blocks, sections]
import ./[curve, impulses, models]

{.push raises: [].}

const headings = @["model", "impulse", "after", "change"]

type Row = object ## what the section shows of one model
  model: Model
  impulse: Option[float] ## what the ride added; none: the model does not count it
  before, after: float ## the curve just before the ride starts, and when it ends

func impulseText(x: float): string =
  ## An impulse: a whole number, with commas.
  count(int64(round(x)))

func valueText(r: Row): string =
  ## The model after the ride: "52.6".
  fmt"{r.after:.1f}"

func changeText(r: Row): string =
  ## What changed from the start of the ride to its end: "+6.3".
  let x = round(10 * (r.after - r.before)) / 10
  (if x < 0: "-" else: "+") & fmt"{abs(x):.1f}"

func headlineOf(impulse: Option[float], rows: seq[Row]): Piece =
  var figures: seq[Line]
  if impulse.isSome:
    figures.add ~"impulse {impulseText(impulse.get)}"
  for r in rows:
    if r.model.selected:
      figures.add ~"{r.model.name} {valueText(r)} " & note(plain(changeText(r)))
  headline("ff", figures)

func tableOf(rows: seq[Row]): Piece =
  var models = grid(headings)
  for r in rows:
    models.rows.add row(
      @[
        plain(r.model.name),
        plain(r.impulse.map(impulseText).get(notRecorded)),
        plain(valueText(r)),
        plain(changeText(r)),
      ],
      selectedIf(r.model.selected),
    )
  piece(models)

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  if st.db.scalar(
    int, "select count(*) from impulse_lump where activity_id = :id", id = id
  ) == 0:
    return @[]
  let (startT, endT) = st.db
    .queryOne(
      tuple[startT, endT: int64],
      "select start_epoch, end_epoch from activity where id = :id",
      id = id,
    )
    .get((0'i64, 0'i64))
  let impulse = st.db.scalar(
    Option[float], "select " & rideImpulseSql(":user", ":id"), user = st.userId, id = id
  )
  var rows: seq[Row]
  for m in load(st.db, st.userId, Model):
    let v = curveAt(lumpsOf(st.db, m), m.decayD, [startT - 1, endT])
    rows.add Row(
      model: m, impulse: rideImpulse(st.db, id, m), before: v[0], after: v[1]
    )
  result = @[headlineOf(impulse, rows)]
  if rows.len > 0:
    result.add tableOf(rows)

proc contribution*(): Contribution =
  ## What a ride did to the models, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "ff",
      tables: @[
        "activity", "tagged", "impulse", "impulse_lump", "ff_model", "ff_model_pattern"
      ],
      summary: ~"the ride's impulse, and what it did to each model (see `nch ff`)",
      read: read,
    ),
  )
