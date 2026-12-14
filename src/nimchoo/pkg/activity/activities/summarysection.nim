## The ride, as a section of the summary of an activity (`summary/sections`): its times, its speeds (while active, from
## start to end, and the greatest: `activityvalues`), and when it began and ended (the headline); the values of the
## activities that say they are in a ride (`Value.inRide`: its distance, elapsed time and ascent), each with the rider's
## places among the rider's rides (`ranks`, each the better as its value says), with their medals, and then its totals
## up to the ride if it adds up (all time and the twelve months before it, `ranks.totals`), in one table of a row for
## each, named by the value; then its tags, and a warning for any kind of sensor it lacks that
## the rides before it had (`tags/devices`).  The title of the page already says the distance and the active time.

import std/[options, sequtils, strformat, strutils, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/time/time
import ../../library/ui/[interval, quantity, units]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/[active, describe]
import ../../spine/user/session
import ../../registry/subject/values
import ../ranks/[places, ranks]
import ../tags/devices
import ../../view/summary/sections

{.push raises: [].}

type Figure = object ## a value ranked, as the ride's table shows it
  value: Value
  sums: array[Period, Option[float]]
    ## the rider's totals (`ranks.totals`); none of a value that does not add up
  places: array[Period, Option[Place]] ## the ride's places; none when it has no figure

type Ride = object ## what the section shows of an activity
  startT, endT: int64 ## Unix seconds
  distanceM: Option[float]
  activeS: float
  totalS: float
  maxKmh: Option[float] ## the greatest speed (`activityvalues.max_speed_kmh`)
  tags: seq[string] ## in the order of their folded forms
  missing: seq[Missing] ## the kinds of sensor it lacks that the rides before it had
  figures: seq[Figure]
    ## of the values in a ride (`Value.inRide`) that have a total or a place

const
  totalPeriods = [pdThen, pdThenTwelveMonths]
    ## the periods of the totals: those looking back from the ride (from today, they would be the same for every ride)
  placePeriods = [pdThen, pdThenTwelveMonths, pdAllTime, pdTwelveMonths]
    ## the periods of the places, in their columns: those of the totals first, beside them

func speedText(r: Ride, t: float): string =
  ## "21.8kmh": the distance over the time `t`; not recorded if either is missing.
  if r.distanceM.isNone or t <= 0:
    return notRecorded
  written(quSpeed, r.distanceM.get / t * 3.6)

proc lines(r: Ride, zone: Timezone): seq[Line] =
  let clock = proc(t: int64): string =
    dateTimeText(UnixTime(t), zone)[11 .. 15]
  result.add ~"<em ride> {r.distanceM.map(km).get(notRecorded)} @ {interval(r.activeS)},{interval(r.totalS)}: {speedText(r, r.activeS)},{speedText(r, r.totalS)}"
  if r.maxKmh.isSome:
    result[^1].add ~", <hide max> {written(quSpeed, r.maxKmh.get)}"
  if r.figures.len > 0:
    result.add ~""
    result.add headingsLine(
      @[""] & (placePeriods.toSeq & totalPeriods.toSeq).mapIt($it)
    )
    for f in r.figures:
      var cells = @[plain(f.value.name)]
      for p in placePeriods:
        cells.add placeCell(f.places[p])
      for p in totalPeriods:
        cells.add plain(
          if f.sums[p].isSome:
            f.value.quantity.written(f.sums[p].get)
          else:
            notRecorded
        )
      result.add rowLine(cells)
  if r.tags.len > 0:
    result.add ~""
    var tags = ~"<em tags>"
    for t in r.tags:
      tags.add ~" <tag {t}>"
    result.add tags
  for m in r.missing:
    result.add missingLine(m)

func rideFigure(v: Value): RideFigure =
  ## The value's figures of every activity that has one, as `ranks` takes them.
  RideFigure(
    rows:
      sqlOf("select * from (select a.id as activity_id, a.start_epoch as at_epoch, ") &
      v.sql &
      sqlOf(
        " as figure from activity a join file f on f.id = a.file_id) where figure is not null"
      ),
    better: (if v.descending: btHigher else: btLower),
  )

proc figuresOf(
    st: Session, ext: Extensions, id: int64
): seq[Figure] {.raises: [StoreError].} =
  ## The rider's totals and the ride's places of the values in a ride, in the order of the registry, those with either
  ## (no ride has an ascent when the program cannot work one out); a total only of a value that adds up.
  let now = getTime()
  for v in valuesOf(ext.get(valuePoint), "activities").filterIt(it.inRide):
    let placed = places(st, rideFigure(v), ActivityId(id), now)
    var f = Figure(value: v)
    case v.total
    of toSum:
      f.sums = totals(st, rideFigure(v), ActivityId(id), now)
    of toMax, toNone:
      discard
    if placed.isSome:
      f.places = placed.get
    if placed.isSome or totalPeriods.anyIt(f.sums[it].isSome):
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
    missing: missingOf(st, ActivityId(id)),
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
      summary: ~"the times and speed of the ride, when it began and ended, the places and totals of its distance, time and ascent, its tags, and a sensor it lacks that the rides before had",
      read: read,
    ),
  )
