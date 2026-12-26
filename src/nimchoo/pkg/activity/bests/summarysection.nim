## The best times of a ride, as a section of the summary of an activity (`summary/sections`): a row for each target it
## reached (`targets`), the time, where in the ride it began (the distance and the time from the start: "12.3km@20m10s")
## and its places among the rider's best times over the target (`ranks`, which says the periods); a place among the
## first three carries its medal.  The name of a target opens its page (`ridesection.nim`).  The headline says the medals.  Each row says when it was ridden, which the
## window shows on the profile of the ride (`blocks.Piece.about`).

import std/[options, sequtils, tables, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[interval, laidout, units]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[ranking, subject, targets]

{.push raises: [].}

const headings = @["target", "time", "offset"] & Period.mapIt($it)

type Row = object ## what a row shows that the standing does not
  startM: Option[float]
  startS: float ## from the start of the ride

func offsetText(r: Row): Amount =
  ## "12.3km@20m10s": where it began, as a distance and a time from the start (as the ride line has a distance @ a
  ## time).
  Amount($r.startM.map(km).get(noAmount) & "@" & $exactInterval(r.startS))

func pieces(standings: seq[Standing[Target]], rows: Table[Target, Row]): seq[Piece] =
  ## The headline, then the table.
  var bests = grid(headings)
  for s in standings:
    bests.rows.add row(
      @[
        s.group.shown,
        lineOf(exactInterval(s.figure)),
        lineOf(offsetText(rows.must(s.group))),
      ] & s.places.mapIt(placeCell(it)),
      id = some(s.group.thingId),
    )
  let targets = Things(subject: bestsName, column: 0, all: true)
  let ridden = standings.mapIt(some(stretch(it.at, it.at + it.figure)))
  @[headline("bests", medals(standings)), piece(bests, some(targets), about = ridden)]

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let standings = standings(st, bestTimes, ActivityId(id), getTime())
  if standings.len == 0:
    return @[]
  var rows: Table[Target, Row]
  for (target, startM, startS) in st.db.query(
    (Target, Option[float], float),
    "select b.target, b.start_m, b.start_epoch - a.start_epoch from best b " &
      "join activity a on a.id = b.activity_id where b.activity_id = :id",
    id = id,
  ):
    rows[target] = Row(startM: startM, startS: startS)
  pieces(standings, rows) # (in the order of the targets: their numbers)

proc contribution*(): Contribution =
  ## The best times of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "bests",
      tables: @["activity", "file", "tagged", "best"],
      summary: ~"the ride's best times over distances, and up climbs of each category, with their places and medals",
      read: read,
    ),
  )
