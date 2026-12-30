## The rides with a tag, as the section of its summary (`summary/sections`): how many, how far and
## how long in all, then a row each, the newest first, its distance and active time, the selected in the selection's
## colour; the window opens a ride from its name, and sorts the table by it (when it started) or by its distance.

import std/[options, tables]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/lookup/lookup
import ../../library/ui/[interval, laidout, units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/active
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/subjects
import ../../view/summary/[blocks, sections]
import ./subject

{.push raises: [].}

const tagHeadings = @["ride", "distance", "active"]
  ## the headings of a ride's cells: the ride (which the window opens), its distance, its active time

type Tagged = object ## a ride with the tag, as its row shows it
  id: int64
  distanceM: Option[float]
  activeS: float
  selected: bool

proc readRides(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  ## The user's rides with the tag `id`: the headline, then a row each.  None: the user has none.
  let which = sqlOf(
      "(select t.activity_id from activity_tag t join activity a on a.id = t.activity_id join file f on f.id = a.file_id where t.tag_id = :tag and f.user_id = :tagUser)"
    )
    .with("tag", id)
    .with("tagUser", st.userId)
  let rides = st.db.query(
    Tagged,
    sqlOf("select a.id, a.distance_m, " & activeSql() & ", a.id in ") &
      selectedSql(st.userId) & " from activity a where a.id in " & which &
      " order by a.start_epoch desc, a.id desc",
  )
  if rides.len == 0:
    return @[]
  var labels = initTable[int64, string]()
  for p in picksWhere(st, which):
    labels[p.id] = p.label
  var g = grid(tagHeadings)
  var distanceM, activeS = 0.0
  for r in rides:
    distanceM += r.distanceM.get(0.0)
    activeS += r.activeS
    g.rows.add row(
      @[
        plain(labels.must(r.id)),
        (if r.distanceM.isSome: lineOf(km(r.distanceM.get))
        else: plain(notRecorded)),
        lineOf(interval(r.activeS)),
      ],
      selectedIf(r.selected),
      id = some(r.id),
    )
  let sorts = @[
    ColumnSort(heading: SortColumn(column: 0, key: some("start"))),
    ColumnSort(heading: SortColumn(column: 1, key: some("distance"))),
  ]
  @[
    headline(
      "rides",
      plain(count(rides.len)),
      figureAt(lineOf(km(distanceM)), lineOf(interval(activeS))),
    ),
    piece(g, some(Things(subject: "activities", column: 0)), sorts),
  ]

proc contribution*(): Contribution =
  ## The rides with a tag, offered to the summary of the tags.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "tags",
      name: "rides",
      tables: @["tagged", "activity", "file", "ride_break", "activity_selection"],
      summary: ~"the rides with the tag, the newest first, with their distance and active time, and how far and long in all (the selected in colour)",
      read: readRides,
    ),
  )
