## The activities as a subject (`subject/subjects`): what the views show by default, with the user's selection of them,
## and the selected activities one by one (`pickActivities`), for the views that show them so (`activity` of the plot is
## the same list).

import std/[options, times]
import ../../../core/markup
import ../../../core/[errors, extension]
import ../../resource/db/[sqltext, statement]
import ../../format/fit/time
import ../../spine/importer/[active, describe]
import ../../spine/selection/selection
import ../../registry/subject/subjects
import ../tags/sport
import ../../spine/user/session
import ./sorting

{.push raises: [].}

proc pickActivities*(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The selected activities in the selection's order (`--sort`, kept with it; else the newest first), each said the
  ## standard way (`importer/describe`: when it started and ended, the sport, where).
  let zone = local()
  for (id, startEpoch, endEpoch, sport, distance, active, place, name) in st.db.query(
    (int64, int64, int64, string, Option[float], float, Option[string], Option[string]),
    sqlOf(
      "select a.id, a.start_epoch, a.end_epoch, " & sportSql() & ", a.distance_m, " &
        activeSql() &
        ", nullif(a.start_place, ''), nullif(a.name, '') from activity a where a.id in "
    ) & selectedSql(st.userId) & sqlOf(" order by ") &
      activityOrderSql(keptActivityOrder(st)),
  ):
    let (s, subSport) = sportParts(sport)
    let info = ActivityInfo(
      startT: UnixTime(startEpoch),
      endT: UnixTime(endEpoch),
      sport: s,
      subSport: subSport,
      distanceM: distance,
      activeS: active,
      place: place,
      name: name,
    )
    result.add Pick(id: id, start: startEpoch, label: activityLine(info, zone))

proc selected(st: Session): int {.raises: [StoreError].} =
  selectedCount(st)

const activitiesSubject = Subject(
  name: "activities",
  summary: ~"the activities of the selection (see `nch activities --select`)",
  selected: selected,
  emptyHint: ~"see `nch activities --select`",
  pick: some[PickList](pickActivities),
)

proc contribution*(): Contribution =
  ## The activities, offered to the subjects.
  contribute(subjectPoint, activitiesSubject)
