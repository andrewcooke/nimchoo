## The frames of a plot: what the packages that manage a subject contribute for the plot to draw.  The plot is a view; a
## frame is a set of series over time about a subject (a CSV file), made by the package that knows the subject, so the plot
## needs nothing of the packages above it.  This is an extension point of this package (`plotFramePoint`).
##
## A frame says which subject it is a frame of, its name, what it is, whether a plot of that subject shows it unless told
## otherwise, whether it reads the selection of the subject, which tables it reads, what its values are (`unit`, the label
## of its axis), how its series are drawn (`mark`: lines, or bars a day wide), and its **axis**, which says how it is made:
## over **days** (`axDays`: for a period of time, as the impulse and the fitness are) or over the time of **one activity**
## (`axActivity`: for an activity, by its id, as its heart rate is; the page overlays the activities ticked, each from
## its start; a frame whose values grow along the activity, `along`, can be the x axis instead: the distance).  The frames
## of a subject share an axis (a test checks it): the page draws them on one.  A frame gives its
## series (each a name and its points; a NaN value breaks a line, and the plot breaks the lines over one
## activity at its subject's gaps, `Subject.gaps`: a pause) and, for `--file`, lines said after the files
## (the latest values).  A frame that fails raises `StoreError` with what to say.  The page draws each frame shown in a
## panel of its own, one above the other, on the same axis.

import std/[math, options, times]
import ../../../core/[errors, extension, ids, line]
import ../../spine/user/session
import ../../registry/subject/subjects

{.push raises: [].}

type
  Mark* = enum ## How a frame's series are drawn.
    mkLine ## a line through the points
    mkBar ## a bar for each point, a day wide (the point is the start of its day)
    mkRule
      ## a mark at each point across every panel (not a panel of its own): the breaks of a ride.  A point's value is a
      ## length in seconds; each series is drawn as the frame's `styles` say (a line, or on the time axis a band over
      ## the length), and the value is said on hover

  Point* = tuple[t: int64, value: float] ## an instant (Unix seconds) and a value

  Series* = object ## One line (or set of bars) of a frame.
    name*: string ## "default": what the legend says
    points*: seq[Point] ## in time order

  Period* = object ## The period of time a plot shows.
    first*: Option[int64]
      ## the instant it starts (`--after`); none: as early as there are data
    last*: int64
      ## the instant it ends: the end of the last day (`--before`, else of today)
    now*: int64 ## when it is made
    zone*: Timezone ## whose days: the user's (this computer's)

  PlotData* = object ## What a frame made.
    series*: seq[Series]
    notes*: seq[Line] ## said after the files with `--file` (the latest values, ...)
    warnings*: seq[Line] ## said to the user ("no model is selected")

  MakePlot* =
    proc(st: Session, period: Period): PlotData {.nimcall, raises: [StoreError].}
    ## Make the frame from the data as they are now, for the user of the session (in a transaction that only reads: what
    ## it needs written is brought up to date first, its `needs`).

  MakeActivityPlot* =
    proc(st: Session, activity: ActivityId): PlotData {.nimcall, raises: [StoreError].}
    ## Make the frame of one activity from the data as they are now (a series of its points at their own times: the page
    ## puts them from the activity's start).

  Axis* = enum ## What a frame is drawn over, and so how it is made.
    axDays ## days: made for a period of time
    axActivity ## the time of one activity: made for an activity

  RuleStyle* = object ## How the points of one series of a frame of rules are drawn.
    series*: string ## the series it is for ("pause")
    colour*: string ## "#d62728"
    band*: bool
      ## over time, a band from the point for its value in seconds (else, and over distance, a line)
    fadeToS*: Option[float]
      ## its darkness grows with its value, to the full at this many seconds (a pause: barely seen at 0 s); none: full
    alone*: bool
      ## drawn only when one thing is ticked (with several, whose it is could not be seen)

  LineStyle* = object
    ## How one series of a frame of lines over activities is drawn, when not as the others are (in full, in the ride's colour).
    series*: string ## the series it is for ("device")
    opacity*: float ## of the ride's colour: 0.3 is faint
    alone*: bool
      ## drawn only when one ride is ticked (with several, it would be lines too many to tell apart)

  PlotFrame* = object
    subject*: string ## the subject it is a frame of ("ff")
    name*: string
      ## what the user types after `--frames` ("fitness"); unique within the subject
    summary*: string ## one line
    shown*: bool ## drawn when `--frames` is not given
    readsSelection*: bool ## whether it is made from the selection of the subject
    tables*: seq[string] ## the tables it reads
    needs*: seq[string]
      ## the tasks of `upkeep/tasks` whose work it reads ("impulses"), brought up to date first: then it only reads
    unit*: string ## what its values are: the label of its axis
    mark*: Mark
    styles*: seq[RuleStyle]
      ## for rules: how each series is drawn (a series with none is not)
    lines*: seq[LineStyle]
      ## for lines over activities: the series drawn otherwise than in full (each ride's series are lines of their own)
    case axis*: Axis
    of axDays:
      make*: MakePlot
    of axActivity:
      makeActivity*: MakeActivityPlot
      along*: bool
        ## its values grow along the activity (the distance), so the page offers it as the x axis instead of the time; it is
        ## hidden while it is the x axis (against itself it would be a diagonal)
      several*: bool
        ## drawn only when several things are ticked (the distance against time: who was ahead, and when; with one ride a
        ## line rising left to right)

const plotFramePoint* = extensionPoint(PlotFrame, "plot/frames")
  ## The frames the packages that manage a subject offer the plot.

const
  deviceSeries* = "device"
    ## the series of what the device recorded, drawn faint beside what is shown from it (a ride's altitude, a run's
    ## steps)
  recordedOpacity* = 0.3
    ## what a device recorded, beside what is shown from it, is always the lightest line (the author, 2026-11-30)

func breakAt*(points: seq[Point], gaps: seq[TimeGap]): seq[Point] =
  ## The points with a NaN between two that have a gap between them (nothing was recorded there), so that the line
  ## breaks.  Both in time order.
  var k = 0
  for i, (t, v) in points:
    if i > 0:
      let before = points[i - 1][0]
      while k < gaps.len and gaps[k].t1 <= before:
        inc k
      if k < gaps.len and gaps[k].t0 < t:
        result.add (t, NaN)
    result.add (t, v)

func inPeriod*(period: Period, t: int64): bool =
  ## Whether an instant is in the period.
  (period.first.isNone or t >= period.first.get) and t <= period.last
