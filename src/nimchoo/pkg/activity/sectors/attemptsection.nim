## The sectors of a kind's selection one by one, and a sector's attempts as a section of their summary (a climb's):
## what a kind's subject offers the summary (`subject/subjects`, `summary/sections`), the same for every kind.
## Each sector is titled as its kind describes it (`kinds.describe`); its section is the user's attempts on it, the
## fastest first, each with its speed (over the length of the sector, so that the faster always has the greater), its places among the user's attempts (`ranks`, the same places as the efforts of a ride:
## `summarysection.nim`) and the ride (which the window opens), those of the selected rides in the selection's colour.
## In the window each place (`all`, the best first, is the table's own order) and the ride (by its start) sort the
## table; the time does not, `all` giving the same order.

import std/[algorithm, options, sequtils, strutils, tables, times]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[laidout, quantity, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/describe
import ../../spine/user/session
import ../../registry/subject/[sort, subjects]
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[chosen, kinds, ranks, sorting]

{.push raises: [].}

const attemptHeadings =
  @["time"] & Period.mapIt($it) &
  @["ride"]
    ## the headings of an attempt's cells: the time, the places (`Period`, in its order), the ride

func label(d: Described): string =
  ## "Farellones₃ (HC, 14.5km, +1,052m, 7.2%)": the sector's name, then the rest of its description (a pick's label is
  ## text).
  let texts = d.cells.mapIt(it.plainText)
  if texts.len < 2:
    texts.join
  else:
    texts[0] & " (" & texts[1 ..^ 1].join(", ") & ")"

proc sectorPicks(
    st: Session, k: SectorKind, ids: seq[int64]
): seq[Pick] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind, in that order, each said as its kind describes it.  A sector has no time of its
  ## own, so no `start`.
  var described = initTable[int64, Described]()
  for d in k.describe(st, ids):
    described[d.id] = d
  for id in ids:
    result.add Pick(id: id, start: none(int64), label: label(described.must(id)))

proc pickSectors*(
    st: Session, k: SectorKind, order = none(Sorting)
): seq[Pick] {.raises: [StoreError].} =
  ## The sectors of the kind in the user's selection, in the order (none: the selection's).
  sectorPicks(st, k, chosenOf(st, k, order))

proc allSectors*(
    st: Session, k: SectorKind, order = none(Sorting)
): seq[Pick] {.raises: [StoreError].} =
  ## The sectors of the kind (but the retired), in the order (none: the kind's own, `kinds.naturalSql`, as its command
  ## lists them).
  let orderBy = (if order.isSome: orderSql(k, order.get)
  else: sqlOf(k.naturalSql))
  sectorPicks(
    st,
    k,
    st.db.query(
      int64,
      sqlOf("select s.id from ") & k.source & sqlOf(" where s.retired = 0 order by ") &
        orderBy,
    ),
  )

proc rankSectors*(
    st: Session, k: SectorKind, ids: seq[int64], order: Sorting
): seq[int64] {.raises: [StoreError].} =
  ## The sectors `ids` of the kind in the order.
  st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source &
      sqlOf(" where s.id in (select value from json_each(:ids)) order by ").with(
        "ids", jsonList(ids)
      ) & orderSql(k, order),
  )

proc readAttempts(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  ## The user's attempts on the sector `id`, the fastest first: the headline (how many, and their medals), then a row
  ## each.  None: the user has not ridden it.
  let standings = standingsIn(st, effortTimes, id, st.userId, getTime())
  if standings.len == 0:
    return @[]
  var byEffort = initTable[(ActivityId, float), Attempt]()
  for a in attemptsOn(st, @[id]).getOrDefault(id):
    byEffort[(a.activityId, a.at)] = a
  let zone = local()
  let length =
    st.db.scalar(float, "select length_m from sector where id = :id", id = id)
  var attempts = grid(attemptHeadings)
  for s in standings:
    let a = byEffort.must((s.ride, s.at))
    attempts.rows.add row(
      @[timeOver(length, s.figure)] & s.places.mapIt(placeCell(it)) &
        @[plain(activityLine(a.activity, zone))],
      selectedIf(a.selected),
      id = some(int64(s.ride)),
    )
  let rides = Things(subject: "activities", column: attemptHeadings.high)
  var sorts: seq[ColumnSort] # (each place, the best first; the ride by when it started)
  for p in Period:
    let placed = toSeq(0 ..< standings.len).filterIt(standings[it].places[p].isSome)
    let best = placed.sortedByIt(standings[it].places[p].get.rank)
    sorts.add ColumnSort(
      heading: SortColumn(column: 1 + ord(p), key: none(string)),
      orders: some(Orders(better: best, worse: best.reversed)),
    )
  sorts.add ColumnSort(
    heading: SortColumn(column: attemptHeadings.high, key: some("start"))
  )
  let ridden = standings.mapIt(some(byEffort.must((it.ride, it.at)).extent.stretch))
  @[
    headline("efforts", plain(count(standings.len)), note(medals(standings))),
    piece(attempts, some(rides), sorts, ridden),
  ]

func attemptSection*(k: SectorKind): SummarySection =
  ## The attempts on a sector of the kind, offered to the summary of the kind's subject (named as the kind is).
  SummarySection(
    subject: k.name,
    name: "efforts",
    tables: @["activity", "activity_selection", "file", "tagged", "effort", "sector"],
    summary: ~"your efforts on the {k.one}, the fastest first, with their places and medals (those of the selected rides in colour)",
    read: readAttempts,
  )
