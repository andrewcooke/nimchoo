## The ride, as a section of the summary of an activity (`summary/sections`): its times, its speeds (while active, from
## start to end, and the greatest: `activityvalues`), and when it began and ended (the headline); the values of the
## activities that say they are in a ride (`Value.inRide`: its distance, elapsed time and ascent), each with the rider's
## places among the rider's rides (`ranks`, each the better as its value says), with their medals, and then its totals
## up to the ride if it adds up (all time and the twelve months before it, `ranks.totals`), in one table of a row for
## each, named by the value; then its temperature while active, if recorded (the average, and the lowest and highest:
## `temperature`); then its tags, each opening its page (among all the tags: the rides with it, `tagsection`); and a warning for any kind of sensor it lacks that
## the rides before it had (`tags/devices`).  The title of the page already says the distance and the active time.

import std/[options, sequtils, strformat, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/ui/[interval, quantity, units]
from ../../library/ui/laidout import Jump, Thing
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/active
import ../../spine/user/session
import ../../registry/subject/values
import ../ranks/[places, ranks]
import ../tags/devices
import ../../view/summary/[blocks, sections]
import ./temperature

{.push raises: [].}

type Figure = object ## a value ranked, as the ride's table shows it
  value: Value
  sums: array[Period, Option[float]]
    ## the rider's totals (`ranks.totals`); none of a value that does not add up
  own: Option[float] ## the ride's
  places: array[Period, Option[Place]] ## the ride's places; none when it has no figure

type Tagged = object ## a tag of the ride
  tag: string
  id: int64 ## (it opens the tag's page: internal, never shown)

type Ride = object ## what the section shows of an activity
  startT, endT: int64 ## Unix seconds
  distanceM: Option[float]
  activeS: float
  totalS: float
  maxKmh: Option[float] ## the greatest speed (`activityvalues.max_speed_kmh`)
  temperature: Option[Temperature] ## while active; none if not recorded
  tags: seq[Tagged] ## in order
  missing: seq[Missing] ## the kinds of sensor it lacks that the rides before it had
  figures: seq[Figure]
    ## of the values in a ride (`Value.inRide`) that have a total or a place

const totalPeriods = [pdThen, pdThenTwelveMonths]
  ## the periods of the totals: those looking back from the ride (from today, they would be the same for every ride)

func speedText(r: Ride, t: float): Amount =
  ## "21.8kmh": the distance over the time `t`; not recorded if either is missing.
  if r.distanceM.isNone or t <= 0:
    return noAmount
  written(quSpeed, r.distanceM.get / t * 3.6)

func pieces(r: Ride): seq[Piece] =
  ## The headline, the table of the ride's figures, its temperature, its tags, and what it is missing.
  var speeds = @[lineOf(speedText(r, r.activeS)), lineOf(speedText(r, r.totalS))]
  if r.maxKmh.isSome:
    speeds.add greatest(written(quSpeed, r.maxKmh.get))
  let climbed = r.figures.filterIt(it.value.quantity == quHeight and it.own.isSome)
  result.add headline(
    "ride",
    dotted(
      ~"{r.distanceM.map(km).get(noAmount)}@{interval(r.activeS)}",
      lineOf(interval(r.totalS)),
    ),
    dotted(speeds),
    dotted(climbed.mapIt(lineOf(it.value.quantity.written(it.own.get)))),
  )
  if r.figures.len > 0:
    var figures = grid(@[""] & (Period.toSeq & totalPeriods.toSeq).mapIt($it))
    for f in r.figures:
      var cells = @[plain(f.value.name)]
      for p in Period:
        cells.add placeCell(f.places[p])
      for p in totalPeriods:
        cells.add lineOf(
          if f.sums[p].isSome:
            f.value.quantity.written(f.sums[p].get)
          else:
            noAmount
        )
      figures.rows.add row(cells)
    result.add piece(figures)
  if r.temperature.isSome:
    let t = r.temperature.get
    result.add headline(
      "temperature",
      lineOf(written(quTemperature, t.average)),
      lineOf(writtenRange(quTemperature, some(t.lowest), some(t.highest))),
    )
  if r.tags.len > 0:
    let tags = r.tags.mapIt(
      Item(
        line: ~"<tag {it.tag}>",
        jump: some(Jump(thing: Thing(subject: "tags", id: it.id), all: true)),
      )
    )
    result.add headline("tags", tags)
  for m in r.missing:
    result.add piece(missingLine(m))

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
    let own = standing(st, rideFigure(v), ActivityId(id), now)
    var f = Figure(value: v)
    case v.total
    of toSum:
      f.sums = totals(st, rideFigure(v), ActivityId(id), now)
    of toMax, toNone:
      discard
    if own.isSome:
      f.own = some(own.get.figure)
      f.places = own.get.places
    if own.isSome or totalPeriods.anyIt(f.sums[it].isSome):
      result.add f

proc taggedOf(st: Session, id: int64): seq[Tagged] {.raises: [StoreError].} =
  ## The ride's tags, in order.
  st.db.query(
    Tagged,
    "select tag, tag_id from tagged where activity_id = :id order by tag",
    id = id,
  )

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let got = st.db.queryOne(
    tuple[
      startT, endT: int64,
      distanceM: Option[float],
      activeS: float,
      maxKmh: Option[float],
    ],
    "select a.start_epoch, a.end_epoch, a.distance_m, " & activeSql() &
      ", max_speed_kmh(a.id) from activity a where a.id = :id",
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
    temperature: readTemperature(st.db, ActivityId(id)),
    tags: taggedOf(st, id),
    missing: missingOf(st, ActivityId(id)),
    figures: figuresOf(st, ext, id),
  )
  pieces(ride)

proc contribution*(): Contribution =
  ## The ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "ride",
      tables: @["activity", "file", "ride_break", "tagged", "series"],
      summary: ~"the times and speed of the ride, when it began and ended, the places and totals of its distance, time and ascent, its temperature while active, its tags, and a sensor it lacks that the rides before had",
      read: read,
    ),
  )
