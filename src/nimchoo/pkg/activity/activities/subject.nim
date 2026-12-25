## The activities as a subject (`subject/subjects`): what the views show by default, with the user's selection of them,
## and the activities one by one (`activityPicking`: the selected, or all), for the views that show them so
## (`activity` of the plot is the same list).

import std/[options, sequtils, times]
import ../../../core/[errors, extension, markup]
import ../../library/time/time
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/describe
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ../tags/sport
import ./sorting

{.push raises: [].}

proc picksWhere*(st: Session, which: Sql): seq[Pick] {.raises: [StoreError].} =
  ## The activities `which` (what follows `where a.id in`, and the order), each said the standard way
  ## (`importer/describe`: when it started and ended, the sport, where).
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
    result.add Pick(id: id, start: some(startEpoch), label: activityLine(info, zone))

proc pickActivities*(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The selected activities in the selection's order (as they were listed when they were chosen).
  picksWhere(
    st, selectedSql(st.userId) & sqlOf(" order by ") & selectionPlaceSql(st.userId)
  )

proc orderedBy(st: Session, order: Sorting): Sql {.raises: [StoreError].} =
  ## What follows `order by`, the keys resolved (a best time's target found).
  activityOrderSql(resolvedOrder(st, order).order)

proc selectedActivities(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The selected activities, in the order (none: the selection's).
  if order.isNone:
    pickActivities(st)
  else:
    picksWhere(st, selectedSql(st.userId) & " order by " & orderedBy(st, order.get))

proc allActivities(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The user's activities (but the retired), in the order (none: the newest first, as `nch activities --all` lists
  ## them).
  picksWhere(
    st,
    sqlOf(
      "(select a.id from activity a join file f on f.id = a.file_id where f.user_id = :allUser) order by "
    )
      .with("allUser", st.userId) & orderedBy(st, order.get(defaultActivityOrder)),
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

func keys(all: seq[Value]): seq[SortKey] =
  activityKeys(activityValues(all))

const activityPicking* =
  Picking(selection: selectedActivities, all: allActivities, keys: keys, rank: rank)
  ## the activities one by one: the selected, or all, in an order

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
