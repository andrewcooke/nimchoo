## The ride, as a section of the summary of an activity (`summary/sections`): its times, its speeds (while active, from
## start to end, and the greatest: `activityvalues`), and when it began and ended (the headline); the places of its
## distance, elapsed time and ascent: the rider's totals up to the ride (all time and the twelve months before it,
## `ranks.totals`) and the ride's places among the rider's rides (`ranks`: those values of the activities,
## `subject/values`, each the better as its value says), with their medals, in one table of a row for each, with no
## labels (the units say which); then its tags.  The title of the page already says the distance and the active time.

import std/[options, sequtils, strformat, strutils, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/time/time
import ../../library/ui/[interval, units]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/[active, describe]
import ../../spine/user/session
import ../../registry/ranks/[places, ranks]
import ../../registry/subject/values
import ../../view/summary/sections

{.push raises: [].}

type Figure = object ## a value ranked, as the ride's table shows it
  value: Value
  sums: array[Period, Option[float]] ## the rider's totals (`ranks.totals`)
  places: array[Period, Option[Place]] ## the ride's places; none when it has no figure

type Ride = object ## what the section shows of an activity
  startT, endT: int64 ## Unix seconds
  distanceM: Option[float]
  activeS: float
  totalS: float
  maxKmh: Option[float] ## the greatest speed (`activityvalues.max_speed_kmh`)
  tags: seq[string] ## in the order of their folded forms
  figures: seq[Figure]
    ## of the values ranked (`rankedValues`) that have a total or a place

const
  rankedValues = ["distance", "elapsed", "ascent"]
    ## the values of the activities whose places and totals are shown, in this order (those the program has)
  totalPeriods = [pdThen, pdThenTwelveMonths]
    ## the periods of the totals: those looking back from the ride (from today, they would be the same for every ride)
  placePeriods = [pdThen, pdThenTwelveMonths, pdAllTime, pdTwelveMonths]
    ## the periods of the places, in their columns: those of the totals first, beside them

func speedText(r: Ride, t: float): string =
  ## "21.8kmh": the distance over the time `t`; not recorded if either is missing.
  if r.distanceM.isNone or t <= 0:
    return notRecorded
  let kmh = r.distanceM.get / t * 3.6
  fmt"{kmh:.1f}kmh"

proc lines(r: Ride, zone: Timezone): seq[Line] =
  let clock = proc(t: int64): string =
    dateTimeText(UnixTime(t), zone)[11 .. 15]
  result.add ~"<em ride> {r.distanceM.map(km).get(notRecorded)} @ {interval(r.activeS)},{interval(r.totalS)}: {speedText(r, r.activeS)},{speedText(r, r.totalS)}"
  if r.maxKmh.isSome:
    let top = formatFloat(r.maxKmh.get, ffDecimal, 1)
    result[^1].add ~", <hide max> {top}kmh"
  if r.figures.len > 0:
    result.add ~""
    result.add headingsLine((totalPeriods.toSeq & placePeriods.toSeq).mapIt($it))
    for f in r.figures:
      var cells: seq[Line]
      for p in totalPeriods:
        cells.add plain(
          if f.sums[p].isSome:
            f.value.quantity.written(f.sums[p].get)
          else:
            notRecorded
        )
      for p in placePeriods:
        cells.add placeCell(f.places[p])
      result.add rowLine(cells)
  if r.tags.len > 0:
    result.add ~""
    var tags = ~"<em tags>"
    for t in r.tags:
      tags.add ~" <tag {t}>"
    result.add tags

func ranked(v: Value): Ranked[int64] =
  ## The value's figures of every activity that has one, as `ranks` takes them (one group).
  Ranked[int64](
    rows:
      sqlOf(
        "select * from (select 0 as grp, a.id as activity_id, a.start_epoch as at_epoch, "
      ) & v.sql &
      sqlOf(
        " as figure from activity a join file f on f.id = a.file_id) where figure is not null"
      ),
    better: (if v.descending: btHigher else: btLower),
  )

func ranked(ext: Extensions): seq[Value] =
  ## The values ranked, those the program has, in their order.
  let values = valuesOf(ext.get(valuePoint), "activities")
  for name in rankedValues:
    result.add values.filterIt(it.name == name)

proc figuresOf(
    st: Session, ext: Extensions, id: int64
): seq[Figure] {.raises: [StoreError].} =
  ## The rider's totals and the ride's places of the values ranked, those with either (no ride has an ascent when the
  ## program cannot work one out).
  for v in ranked(ext):
    let standing = standings(st, ranked(v), ActivityId(id), getTime())
    var f = Figure(value: v, sums: totals(st, ranked(v), ActivityId(id), getTime()))
    if standing.len > 0:
      f.places = standing[0].places
    if standing.len > 0 or totalPeriods.anyIt(f.sums[it].isSome):
      result.add f

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Line] {.nimcall, raises: [StoreError].} =
  let got = st.db.queryOne(
    tuple[
      startT, endT: int64,
      distanceM: Option[float],
      activeS: float,
      maxKmh: Option[float],
      tags: string,
    ],
    "select a.start_epoch, a.end_epoch, a.distance_m, " & activeSql() &
      ", max_speed_kmh(a.id)" &
      """, coalesce((select group_concat(tag, ' ') from (select tag from activity_tag
            where activity_id = a.id order by folded)), '')
        from activity a where a.id = :id""",
    id = id,
  )
  if got.isNone:
    return @[]
  let r = got.get
  let ride = Ride(
    startT: r.startT,
    endT: r.endT,
    distanceM: r.distanceM,
    activeS: r.activeS,
    totalS: float(r.endT - r.startT),
    maxKmh: r.maxKmh,
    tags: r.tags.splitWhitespace,
    figures: figuresOf(st, ext, id),
  )
  let zone = local()
  lines(ride, zone)

proc contribution*(): Contribution =
  ## The ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "ride",
      summary: ~"the times and speed of the ride, when it began and ended, the places and totals of its distance, time and ascent, its tags",
      read: read,
    ),
  )
