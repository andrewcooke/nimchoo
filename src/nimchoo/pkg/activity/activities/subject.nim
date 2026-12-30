## The activities as a subject (`subject/subjects`): what the views show by default, with the user's selection of them,
## and the activities one by one (`activityPicking`: the selected, or all), for the views that show them so
## (`activity` of the plot is the same list).

import std/[options, sequtils, tables, times]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/time/time
import ../../library/ui/units
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/describe
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../tags/sport
import ./[rows, sorting, table]

{.push raises: [].}

proc picksWhere*(st: Session, which: Sql): seq[Pick] {.raises: [StoreError].} =
  ## The activities `which` (what follows `where a.id in`, and the order), each said the standard way
  ## (`importer/describe`: when it started and ended, the sport, where); the short name is the day, and the time where
  ## others of them are of that day.
  let zone = local()
  for (id, startEpoch, endEpoch, sport, place, name) in st.db.query(
    (int64, int64, int64, string, Option[string], Option[string]),
    sqlOf(
      "select a.id, a.start_epoch, a.end_epoch, " & sportSql() &
        ", nullif(a.start_place, ''), nullif(a.name, '') from activity a join file f on f.id = a.file_id where a.id in "
    ) & which,
  ):
    let (s, subSport) = sportParts(sport)
    let info = ActivityInfo(
      startT: UnixTime(startEpoch),
      endT: UnixTime(endEpoch),
      sport: s,
      subSport: subSport,
      place: place,
      name: name,
    )
    result.add Pick(
      id: id,
      start: some(startEpoch),
      short: dayText(info.startT, zone),
      label: activityLine(info, zone),
    )
  let days = result.mapIt(it.short).toCountTable
  for p in result.mitems:
    if days[p.short] > 1:
      p.short = dateTimeText(UnixTime(p.start.get), zone)

proc pickActivities*(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The selected activities in the selection's order (as they were listed when they were chosen).
  picksWhere(
    st, selectedSql(st.userId) & sqlOf(" order by ") & selectionPlaceSql(st.userId)
  )

proc orderedBy(st: Session, order: Sorting): Sql {.raises: [StoreError].} =
  ## What follows `order by`, the keys resolved (a best time's target found).
  activityOrderSql(resolvedOrder(st, order).order)

proc allActivities(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The user's activities (but the retired), the newest first, as `nch activities --all` lists them.
  picksWhere(
    st,
    sqlOf(
      "(select a.id from activity a join file f on f.id = a.file_id where f.user_id = :allUser) order by "
    )
      .with("allUser", st.userId) & orderedBy(st, defaultActivityOrder),
  )

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  ## The activities `ids` in the order.
  st.db.query(
    int64,
    sqlOf(
      "select a.id from activity_all a where a.id in (select value from json_each(:ids)) order by "
    )
      .with("ids", jsonList(ids)) & orderedBy(st, order),
  )

proc table(st: Session): Listed {.nimcall, raises: [StoreError].} =
  ## The activities of `allActivities`, each as `nch activities` lists it, but the name first: many share one, so when
  ## it started is next to it.
  let zone = local()
  let columns = columnsOf(activityValues(st), newSeq[Asked]())
  let values = columns.mapIt(it.value)
  result.grid =
    grid(@["activity"] & activityHeadings[0 ..< firstFigure] & values.mapIt(it.name))
  result.sortedBy =
    @[("activity", "name"), ("start", "start"), ("sport", "tag:sport")] &
    values.mapIt((it.name, it.name))
  let every = sqlOf("a.retired = 0 and f.user_id = :allUser").with("allUser", st.userId)
  # (read in full, to tell those with no positions)
  for r in readRows(
    st,
    orderedRows(true, st.userId, every, activityOrderSql(defaultActivityOrder)),
    columns,
  ):
    var cells = r.cells(r.info(verbose = true), values, zone, verbose = false)
    var name = cells.pop
    if name.text.len == 0:
      name = plain(notRecorded) # (not yet named)
    result.grid.rows.add row(name & cells, r.around, id = some(int64(r.id)))

func keys(all: seq[Value]): seq[SortKey] =
  activityKeys(activityValues(all))

const activityPicking* = Picking(
  selection: pickActivities,
  all: allActivities,
  table: table,
  sorts: Sorts(keys: keys, rank: rank),
) ## the activities one by one: the selected, or all

proc selectedThings*(st: Session): seq[int64] {.nimcall, raises: [StoreError].} =
  ## The numbers of the selected activities, in the selection's order.
  selectedIds(st).mapIt(int64(it))

const activitiesSubject = Subject(
  name: "activities",
  summary: ~"the activities of the selection (see `nch activities --select`)",
  selected: selectedThings,
  emptyHint: ~"see `nch activities --select`",
  pick: some(activityPicking),
)

proc contribution*(): Contribution =
  ## The activities, offered to the subjects.
  contribute(subjectPoint, activitiesSubject)
