## What recorded an activity, as tags (`unit:edge_130_plus`, `sensor:bike_speed`: `step.nim` gives them at import), and
## the sensors that seem to have stopped: a kind of sensor that every ride before it in the `expectedS` before had (at
## least `minCompared` of them) and it has not (a flat battery, a sensor left at home).  A sensor used only now and then
## is never expected, and one that stops is said of the first ride without it: the rides after have that one among those
## before them.  An import warns of a sensor still missing: for each group of rides compared with a new one, the latest
## lacks a kind that stopped and was last seen within the `expectedS` before it (missing for longer, it is gone).  The
## rides compared are those of the same user with the same `bike:` tags (or none) and the same sport (the first part of
## its tag, `sport.topSportSql`), and only those that say what recorded them (a `unit:` tag: a file that names no devices
## says nothing of its sensors).  Worked out when shown, from the tags as they are, so it follows a tag changed or a ride
## added; shown as a warning under the tags in the summary of a ride (`activities`, by `missingLine`) and after an import
## (`missingAfterImport`).

import std/[algorithm, options, strformat, times]
import ../../../core/[errors, ids, line, markup]
import ../../library/time/time
import ../../resource/db/[sqltext, statement]
import ../../spine/importer/after
import ../../spine/user/session
import ../../registry/upkeep/step
import ./sport

{.push raises: [].}

const
  unitKey* = "unit:" ## what a tag that says the head unit starts with
  sensorKey* = "sensor:" ## what a tag that says a kind of sensor starts with
  bikeKey = "bike:"
    ## what a tag that says the bike starts with: the rides compared have the same
  expectedS = 30 * 86_400
    ## how far back the rides compared go: a sensor not ridden with for this long is not expected
  minCompared = 2
    ## the fewest rides compared that make a sensor expected (one may have been a one-off)

type Missing* = object
  ## A kind of sensor an activity lacks that every ride compared with it had.
  sensor*: string ## its kind ("bike_speed")
  bike*: string ## the `bike:` tags of the rides compared, between spaces ("" if none)
  sport*: string ## their sport (the first part of the tag: "cycling")

func bikesSql(activity: string): string =
  ## SQL for the `bike:` tags of the activity (a column), in order, between spaces ('' if none).
  "coalesce((select group_concat(tag, ' ') from (select tag from tagged where activity_id = " &
    activity & " and tag like '" & bikeKey & "%' order by tag)), '')"

func hasUnitSql(activity: string): string =
  ## SQL: that the activity (a column) says what recorded it.
  "exists (select 1 from tagged where activity_id = " & activity & " and tag like '" &
    unitKey & "%')"

func meSql(activity: string): string =
  ## SQL for a CTE `me` of one activity (bound by name): its id, start `t`, user `u`, `bikes` and `sport`, if it says
  ## what recorded it.
  "me as (select a.id, a.start_epoch as t, f.user_id as u, " & bikesSql("a.id") &
    " as bikes, " & topSportSql("a.id") &
    " as sport from activity a join file f on f.id = a.file_id where a.id = " & activity &
    " and " & hasUnitSql("a.id") & ")"

func groupSql(name: string): string =
  ## SQL for a CTE of the rides compared with `me` (`id`, `t`): those of the same user, `bike:` tags and sport that say
  ## what recorded them, at any time.
  name &
    " as (select b.id, b.start_epoch as t from activity b join file f on f.id = b.file_id, me where f.user_id = me.u and " &
    bikesSql("b.id") & " = me.bikes and " & topSportSql("b.id") & " = me.sport and " &
    hasUnitSql("b.id") & ")"

proc missingOf*(st: Session, id: ActivityId): seq[Missing] {.raises: [StoreError].} =
  ## The kinds of sensor the activity lacks that every ride compared with it had (see above), in order of kind.
  let sql = sqlOf(
      "with " & meSql(":id") & ", " & groupSql("grp") & ", " &
        "compared as (select grp.id from grp, me where grp.t >= me.t - :expected and grp.t < me.t) " &
        "select substr(t.tag, " & $(sensorKey.len + 1) & "), me.bikes, me.sport " &
        "from tagged t join compared c on c.id = t.activity_id, me where t.tag like '" &
        sensorKey &
        "%' and not exists (select 1 from activity_tag x where x.activity_id = me.id and x.tag_id = t.tag_id) " &
        "group by t.tag_id having count(distinct t.activity_id) = (select count(*) from compared) " &
        "and (select count(*) from compared) >= :fewest order by t.tag"
    )
    .with("id", int64(id))
    .with("expected", expectedS)
    .with("fewest", minCompared)
  for r in st.db.query(tuple[sensor, bike, sport: string], sql):
    result.add Missing(sensor: r.sensor, bike: r.bike, sport: r.sport)

proc latestOf(
    st: Session, id: ActivityId
): Option[ActivityId] {.raises: [StoreError].} =
  ## The latest of the rides compared with the activity (perhaps itself); none if it says nothing of what recorded it.
  let sql = sqlOf(
      "with " & meSql(":id") & ", " & groupSql("grp") &
        " select id from grp order by t desc, id desc limit 1"
    )
    .with("id", int64(id))
  for r in st.db.query(tuple[id: int64], sql):
    return some(ActivityId(r.id))

proc stillMissing(
    st: Session, id: ActivityId
): seq[(Missing, ActivityId)] {.raises: [StoreError].} =
  ## The kinds of sensor the activity lacks that stopped (were missing, as `missingOf` says, from the first ride
  ## without them) on a ride compared with it, last seen within the `expectedS` before it; each with the ride it
  ## stopped on, in order of kind.
  let sql = sqlOf(
      "with " & meSql(":id") & ", " & groupSql("grp") & ", " &
        "seen as (select substr(x.tag, " & $(sensorKey.len + 1) &
        ") as sensor, max(g.t) as last from tagged x join grp g on g.id = x.activity_id, me " &
        "where x.tag like '" & sensorKey &
        "%' and g.t >= me.t - :expected and g.t < me.t " &
        "and not exists (select 1 from activity_tag y where y.activity_id = me.id and y.tag_id = x.tag_id) " &
        "group by x.tag_id) " &
        "select sensor, (select id from grp where grp.t > seen.last order by t, id limit 1) from seen order by sensor"
    )
    .with("id", int64(id))
    .with("expected", expectedS)
  for r in st.db.query(tuple[sensor: string, first: int64], sql):
    let first = ActivityId(r.first)
    for m in missingOf(st, first):
      if m.sensor == r.sensor:
        result.add (m, first)

func ridesText(m: Missing): string =
  ## The rides compared: "cycling rides on bike:bowman", "running rides with no bike".
  let sport =
    if m.sport.len > 0:
      m.sport & " "
    else:
      ""
  if m.bike.len > 0:
    fmt"{sport}rides on {m.bike}"
  else:
    fmt"{sport}rides with no bike"

func missingLine*(m: Missing): Line =
  ## A sensor missing from a ride, as a warning: "warning: no bike_speed sensor".
  ~"<warn warning: no {m.sensor} sensor>"

func reportText(m: Missing, since: string): string =
  ## What an import says of a kind of sensor still missing from a group of rides (the day it stopped), a warning:
  ## "no bike_speed sensor on the cycling rides on bike:bowman since 2024-11-29".
  fmt"no {m.sensor} sensor on the {ridesText(m)} since {since}"

proc reportMissing(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## A warning for each kind of sensor still missing from the latest ride of each group with a new ride.
  var latest: seq[ActivityId]
  for id in ids:
    let l = latestOf(st, id)
    if l.isSome and l.get notin latest:
      latest.add l.get
  let zone = local()
  for l in latest.sorted:
    for (m, first) in stillMissing(st, l):
      let t = UnixTime(
        st.db.scalar(
          int64, "select start_epoch from activity where id = :id", id = first
        )
      )
      let since = t.toTime.inZone(zone).format("yyyy-MM-dd")
      result.add StepReport(kind: rkWarning, line: plain(reportText(m, since)))

let missingAfterImport* = AfterImport(
  run: reportMissing,
  failed: "the new activities could not be checked for missing sensors",
) ## after an import: the sensors still missing from its groups of rides, as warnings
