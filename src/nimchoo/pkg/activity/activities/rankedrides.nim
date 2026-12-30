## A rider's figures in one group, ranked (`ranks.standingsIn`: the efforts on a climb, the best times over a distance),
## as a table for a section of a summary: a row each, the best first, the figure, its places and the ride, which the
## window opens; those of the selected rides in the selection's colour.  In the window each place (`all`, the best
## first, is the table's own order) and the ride (by its start) sort the table; the figure does not, `all` giving the
## same order.  Each row says when it was ridden, for the pictures of the page (`blocks.Piece.about`).

import std/[algorithm, options, sequtils, sets, tables, times]
import ../../../core/[errors, ids, line, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[laidout, units, vocabulary]
import ../../resource/db/sqltext
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/subjects
import ../ranks/[places, ranks]
import ../../view/summary/blocks
import ./subject

{.push raises: [].}

proc rankedRides[G](
    st: Session,
    standings: seq[Standing[G]],
    shown: proc(figure: float): Line {.noSideEffect, raises: [].},
): Piece {.raises: [StoreError].} =
  ## The table of the figures (times, in seconds), in their order, each as `shown`.
  let headings = @["time"] & Period.mapIt($it) & @["ride"]
  var labels: Table[int64, string]
  let rides = sqlOf("(select value from json_each(:rides))").with(
      "rides", jsonList(standings.mapIt(int64(it.ride)))
    )
  for p in picksWhere(st, rides):
    labels[p.id] = p.label
  let selected = st.selectedIds.toHashSet
  var g = grid(headings)
  for s in standings:
    let ride = int64(s.ride)
    g.rows.add row(
      @[shown(s.figure)] & s.places.mapIt(placeCell(it)) & @[plain(labels.must(ride))],
      selectedIf(s.ride in selected),
      id = some(ride),
    )
  var sorts: seq[ColumnSort] # (each place, the best first; the ride by when it started)
  for p in Period:
    let placed = toSeq(0 ..< standings.len).filterIt(standings[it].places[p].isSome)
    let best = placed.sortedByIt(standings[it].places[p].get.rank)
    sorts.add ColumnSort(
      heading: SortColumn(column: 1 + ord(p), key: none(string)),
      orders: some(Orders(better: best, worse: best.reversed)),
    )
  sorts.add ColumnSort(heading: SortColumn(column: headings.high, key: some("start")))
  piece(
    g,
    some(Things(subject: "activities", column: headings.high)),
    sorts,
    standings.mapIt(some(it.ridden)),
  )

proc rankedSection*[G](
    st: Session,
    ranked: Ranked[G],
    group: G,
    name: string,
    shown: proc(figure: float): Line {.noSideEffect, raises: [].},
): seq[Piece] {.raises: [StoreError].} =
  ## The user's figures in the group, the best first: the headline, `name` ("efforts"), how many and their medals, then
  ## a row each, the figure as `shown`.  Nothing if there are none.
  let standings = standingsIn(st, ranked, group, st.userId, getTime())
  if standings.len > 0:
    result = @[
      headline(name, plain(count(standings.len)), note(medals(standings))),
      rankedRides(st, standings, shown),
    ]
