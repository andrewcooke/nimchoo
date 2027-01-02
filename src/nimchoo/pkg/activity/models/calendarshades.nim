## The shades of the models on a calendar (`calendar/shades`): the user's models called `fitness` and `fatigue` (every
## user starts with them), and form, which is the one less the other; each at the end of every interval the calendar
## asks for (three a day).  What is lacking is worked out first (the task `impulses`, which writes `impulse_lump`:
## `upkeep/tasks`).

import std/[options, sequtils]
import ../../../core/[errors, extension, line, markup]
import ../../spine/user/session
import ../../view/calendar/frames
import ./[curve, impulses, models]

{.push raises: [].}

proc makeCurve(
    st: Session, intervals: seq[Interval], name: string
): ShadeData {.raises: [StoreError].} =
  ## The model called `name`; a warning if there is none.
  let m = find(st.db, st.userId, Model, name)
  if m.isNone:
    result.warnings = @[
      ~"there is no model called {name}, so it cannot be shown (see `nch models --all`)"
    ]
    return
  result.label = name
  result.values = curveAt(lumpsOf(st.db, m.get), m.get.decayD, intervals.mapIt(it.t1))

proc makeForm(
    st: Session, intervals: seq[Interval]
): ShadeData {.raises: [StoreError].} =
  let fitness = makeCurve(st, intervals, fitnessName)
  let fatigue = makeCurve(st, intervals, fatigueName)
  result.warnings = fitness.warnings & fatigue.warnings
  if result.warnings.len == 0:
    result.label = "form"
    for k, x in fitness.values:
      result.values.add x - fatigue.values[k]

proc contributions*(): seq[Contribution] =
  ## The shades of the models, offered to the calendar.
  func shade(name: string, summary: Line, make: auto): Contribution =
    contribute(
      calendarShadePoint,
      CalendarShade(
        name: name, summary: summary, kind: skCurve, tables: modelTables, make: make
      ),
    )

  proc fitness(
      st: Session, intervals: seq[Interval]
  ): ShadeData {.raises: [StoreError].} =
    makeCurve(st, intervals, fitnessName)

  proc fatigue(
      st: Session, intervals: seq[Interval]
  ): ShadeData {.raises: [StoreError].} =
    makeCurve(st, intervals, fatigueName)

  @[
    shade(fitnessName, ~"the model `fitness` (see `nch models`)", fitness),
    shade(fatigueName, ~"the model `fatigue`", fatigue),
    shade("form", ~"form: fitness less fatigue", makeForm),
  ]
