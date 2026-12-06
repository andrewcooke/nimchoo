## The shades of the models on a calendar (`calendar/shades`): the fitness, fatigue and form of the first selected model
## (by name), each at the end of every interval the calendar asks for (three a day), scaled as the model says (`curve`).
## The impulses that are lacking are worked out first (`prepare`).

import std/[options, strformat]
import ../../../core/[errors, extension]
import ../../spine/user/session
import ../../registry/subject/subjects
import ../../view/calendar/frames
import ./[calc, curve, impulses]

{.push raises: [].}

proc makeShade(
    st: Session, intervals: seq[Interval], which: Which
): ShadeData {.raises: [StoreError].} =
  let got = firstModel(st, $which)
  result.warnings = got.warnings
  if got.model.isNone:
    return
  let m = got.model.get
  let lumps = userLumps(st.db, st.userId, m)
  var ends: seq[int64]
  for i in intervals:
    ends.add i.t1
  result.label = fmt"{which} of {m.name}"
  result.values = scaledCurve(m, lumps, which, ends)

proc makeFitness(
    st: Session, intervals: seq[Interval]
): ShadeData {.nimcall, raises: [StoreError].} =
  makeShade(st, intervals, wFitness)

proc makeFatigue(
    st: Session, intervals: seq[Interval]
): ShadeData {.nimcall, raises: [StoreError].} =
  makeShade(st, intervals, wFatigue)

proc makeForm(
    st: Session, intervals: seq[Interval]
): ShadeData {.nimcall, raises: [StoreError].} =
  makeShade(st, intervals, wForm)

proc shade(name, summary: string, make: auto): Contribution =
  contribute(
    calendarShadePoint,
    CalendarShade(
      name: name,
      summary: summary,
      kind: skCurve,
      tables: impulseTables,
      prepare: some(Prepare(ensureFirst)),
      make: make,
    ),
  )

proc contributions*(): seq[Contribution] =
  ## The shades of the models, offered to the calendar.
  @[
    shade("fitness", "the fitness of the first selected model, scaled", makeFitness),
    shade("fatigue", "the fatigue of the first selected model, scaled", makeFatigue),
    shade(
      "form",
      "the form of the first selected model: scaled fitness minus scaled fatigue",
      makeForm,
    ),
  ]
