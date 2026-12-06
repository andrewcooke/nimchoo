## The frames of the models on a plot (`plot/frames`, subject `ff`): the fitness, the fatigue and the form of each selected
## model, a series a model, the first two scaled by the model's scales so that form is their difference
## (`fitness-scale * fitness - fatigue-scale * fatigue`).  Each counts the user's activities whose tags the model chooses,
## all of them (never the activity selection).  The curves are exact, drawn at the end of each day and either side of each
## impulse (`curve.sampleTimes`).  What is lacking is worked out first (the impulses: `prepare`).  With
## `--file` each frame says its latest value for each model, and how it stands among the days before.

import std/[options, strformat, times]
import ../../../core/[errors, extension, line, markup]
import ../../view/plot/frames
import ../../library/ui/style
import ../../registry/subject/subjects
import ../../spine/user/session
import ./[calc, curve, impulses, models, stats]

{.push raises: [].}

func styleOf(which: Which): StyleName =
  case which
  of wFitness:
    styleName"good"
  of wFatigue:
    styleName"bad"
  of wForm:
    styleName"em"

proc makeCurve(
    st: Session, period: Period, which: Which
): PlotData {.raises: [StoreError].} =
  let ms = selectedModels(st.db, st.userId)
  if ms.len == 0:
    result.warnings.add noModel($which)
    return
  let asOf = min(period.now, period.last)
  let label =
    if asOf == period.now:
      fromUnix(asOf).inZone(period.zone).format("yyyy-MM-dd HH:mm")
    else:
      localDate(asOf - 1, period.zone)
  for m in ms:
    let lumps = userLumps(st.db, st.userId, m)
    if lumps.len == 0:
      result.warnings.add ~"the model {m.name} counts no activity with an impulse"
      continue
    let times = sampleTimes(lumps, period.first, period.last, period.zone)
    let values = scaledCurve(m, lumps, which, times)
    var s = Series(name: m.name)
    for k, t in times:
      s.points.add (t, values[k])
    result.series.add s
    # the latest value, against the end of each day before its own
    var standing = none(Standing)
    if lumps[0].t <= asOf:
      let earlier =
        dayEnds(lumps[0].t, civilOf(asOf, period.zone) - secondsPerDay, period.zone)
      let v = scaledCurve(m, lumps, which, earlier & @[asOf])
      standing = some(standing(v[^1], v[0 ..^ 2]))
    result.notes.add noteLine(label, m.name, $which, styleOf(which), standing)

proc makeFitness(
    st: Session, period: Period
): PlotData {.nimcall, raises: [StoreError].} =
  makeCurve(st, period, wFitness)

proc makeFatigue(
    st: Session, period: Period
): PlotData {.nimcall, raises: [StoreError].} =
  makeCurve(st, period, wFatigue)

proc makeForm(st: Session, period: Period): PlotData {.nimcall, raises: [StoreError].} =
  makeCurve(st, period, wForm)

proc frame(name, summary: string, make: MakePlot): PlotFrame =
  PlotFrame(
    subject: "ff",
    name: name,
    summary: summary,
    shown: true,
    readsSelection: true,
    tables: impulseTables,
    prepare: some(Prepare(ensureSelected)),
    unit: name,
    mark: mkLine,
    axis: axDays,
    make: make,
  )

proc contributions*(): seq[Contribution] =
  ## The frames of the models, offered to the plot.
  @[
    contribute(
      plotFramePoint,
      frame("fitness", "the fitness of each selected model, scaled", makeFitness),
    ),
    contribute(
      plotFramePoint,
      frame("fatigue", "the fatigue of each selected model, scaled", makeFatigue),
    ),
    contribute(
      plotFramePoint,
      frame(
        "form", "the form of each selected model: scaled fitness minus scaled fatigue",
        makeForm,
      ),
    ),
  ]
