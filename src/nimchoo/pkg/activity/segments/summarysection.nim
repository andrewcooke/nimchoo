## The efforts of a ride, as a section of the summary of an activity (`summary/sections`): every pass over a segment that
## is not retired, a table for each kind (`segments/kinds`: the climbs ...), each row the segment as its kind describes it
## (the selected first), then the time and its places (`ranks.standings`): all time, at the time, and the last 12 months;
## a place among the first three carries its medal (`places`).  The headline says how many, and the medals.  Two forms:
## the tables, and the compact (`<tc ...>`: no headings or lines, each segment as its kind says with its units in the cells,
## `Described.compact`) for a narrow window.

import std/[options, sequtils, sets, times]
import ../../../core/[errors, extension, ids, line]
import ../../../core/markup
import ../../resource/db/[sqltext, statement]
import ../../view/summary/[blocks, sections]
import ../../library/ui/units
import ../../spine/user/session
import ./[kinds, places, ranks]

import ../../library/ui/interval

{.push raises: [].}

const placeHeadings = @["time"] & Period.mapIt($it)
  ## the headings of the cells after the kind's: the time, then the places (`Period`, in its order)

type Table = object ## the efforts on the segments of one kind
  headings: seq[string]
  rows: seq[(Described, Standing)]

func placeCell(p: Option[Place]): Line =
  if p.isNone:
    return plain(notRecorded)
  let m = p.get.medal
  if m.isSome:
    ~"<{m.get} {placeText(p.get)}>"
  else:
    plain(placeText(p.get))

func best(s: Standing): Option[Medal] =
  ## The best medal of the effort, of any of its places.
  for p in s.places:
    if p.isSome:
      let m = p.get.medal
      if m.isSome and (result.isNone or m.get < result.get):
        result = m

func headline(tables: seq[Table]): Line =
  var n = 0
  var counts: array[Medal, int]
  for t in tables:
    for (_, s) in t.rows:
      inc n
      let m = s.best
      if m.isSome:
        inc counts[m.get]
  result = ~"<em efforts> {n}"
  var first = true
  for m in Medal:
    if counts[m] > 0:
      result.add if first:
        ~": "
      else:
        ~", "
      result.add ~"<{m} {counts[m]} {m}>"
      first = false
  if first:
    result.add ~": <hide no medals>"

func lines(tables: seq[Table], compact: bool): seq[Line] =
  ## The headline, then each table: with its headings, or compact.
  result.add headline(tables)
  for t in tables:
    if not compact:
      result.add headingsLine(t.headings & placeHeadings)
    for (d, s) in t.rows:
      let cells = (if compact: d.compact else: d.cells)
      result.add rowLine(
        cells.mapIt(plain(it)) & @[plain(exactInterval(s.elapsed))] &
          s.places.mapIt(placeCell(it)),
        selected = d.selected,
        compact = compact,
      )

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Form] {.nimcall, raises: [StoreError].} =
  let standings = standings(st, ActivityId(id), getTime(), local())
  if standings.len == 0:
    return @[]
  let shown = st.db.query(
    int64,
    "select id from segment where retired = 0 and id in (select value from json_each(:ids))",
    ids = jsonList(standings.mapIt(it.segment)),
  ).toHashSet
  var tables: seq[Table]
  for kind in ext.get(segmentKindPoint):
    var t = Table(headings: kind.headings)
    for d in kind.describe(st, shown.toSeq):
      for s in standings:
        if s.segment == d.id:
          t.rows.add (d, s)
    if t.rows.len > 0:
      tables.add t
  if tables.len == 0:
    return @[]
  @[lines(tables, false), lines(tables, true)]

proc contribution*(): Contribution =
  ## The efforts of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "efforts",
      summary:
        "the ride's efforts on segments (the selected first), with their places and medals",
      read: read,
    ),
  )
