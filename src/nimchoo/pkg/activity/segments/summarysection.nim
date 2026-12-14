## The efforts of a ride, as a section of the summary of an activity (`summary/sections`): every pass over a segment that
## is not retired, a table for each kind (`segments/kinds`: the climbs ...), each row the segment as its kind describes it
## (the selected first), then the time and its places among the rider's efforts on the segment (`ranks`): all time, at
## the time, and the last 12 months; a place among the first three carries its medal.  The headline says how many, and
## the medals.

import std/[sequtils, sets, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/ui/[interval, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../registry/ranks/[places, ranks]
import ../../view/summary/sections
import ./kinds

{.push raises: [].}

const placeHeadings = @["time"] & Period.mapIt($it)
  ## the headings of the cells after the kind's: the time, then the places (`Period`, in its order)

type Table = object ## the efforts on the segments of one kind
  headings: seq[string]
  rows: seq[(Described, Standing)]

const efforts = Ranked(
  rows: sqlOf(
    "select segment_id as grp, activity_id, start_epoch as at_epoch, elapsed_s as figure from effort"
  ),
  better: btLower,
) ## the efforts' times, ranked among those on the same segment

func lines(tables: seq[Table]): seq[Line] =
  ## The headline, then each table.
  result.add headline("efforts", tables.mapIt(it.rows.mapIt(it[1])).concat)
  for t in tables:
    result.add headingsLine(t.headings & placeHeadings)
    for (d, s) in t.rows:
      result.add rowLine(
        d.cells.mapIt(plain(it)) & @[plain(exactInterval(s.figure))] &
          s.places.mapIt(placeCell(it)),
        selectedIf(d.selected),
      )

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Line] {.nimcall, raises: [StoreError].} =
  let standings = standings(st, efforts, ActivityId(id), getTime(), local())
  if standings.len == 0:
    return @[]
  let shown = st.db.query(
    int64,
    "select id from segment where retired = 0 and id in (select value from json_each(:ids))",
    ids = jsonList(standings.mapIt(it.group)),
  ).toHashSet
  var tables: seq[Table]
  for kind in ext.get(segmentKindPoint):
    var t = Table(headings: kind.headings)
    for d in kind.describe(st, shown.toSeq):
      for s in standings:
        if s.group == d.id:
          t.rows.add (d, s)
    if t.rows.len > 0:
      tables.add t
  if tables.len == 0:
    return @[]
  lines(tables)

proc contribution*(): Contribution =
  ## The efforts of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "efforts",
      summary: ~"the ride's efforts on segments (the selected first), with their places and medals",
      read: read,
    ),
  )
