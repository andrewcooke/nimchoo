## What recorded an activity, as tags (`unit:edge_130_plus`, `sensor:bike_speed`: `step.nim` gives them at import), and
## the sensors that seem to have stopped: a kind of sensor that every ride before it in the `expectedS` before had (at
## least `minCompared` of them) and it has not (a flat battery, a sensor left at home).  A sensor used only now and then
## is never expected, and one that stops is said once, on the first ride without it: the rides after have that one
## among those before them.  The rides compared are those of the same user with the same `bike:` tags (or none) and the
## same sport (the first part of its tag, `sport.topSportSql`), and only those that say what recorded them (a `unit:`
## tag: a file that names no devices says nothing of its sensors).  Worked out when shown, from the tags as they are,
## so it follows a tag changed or a ride added; shown in red, under the tags in the summary of a ride (`activities`, by
## `missingLine`) and after an import (`missingAfterImport`).

import std/[algorithm, options, sequtils, strformat, strutils, tables, times]
import ../../../core/[errors, ids, line, markup]
import ../../library/time/time
import ../../library/ui/units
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
  shownDays = 3
    ## the most days an import's report names for one kind of sensor (the latest)

type Missing* = object
  ## A kind of sensor an activity lacks that every ride compared with it had.
  sensor*: string ## its kind ("bike_speed")
  bike*: string
    ## the `bike:` tags of the rides compared, as given, between spaces ("" if none)
  sport*: string ## their sport (the first part of the tag, folded: "cycling")
  rides*: int ## how many rides were compared

func bikesSql(activity: string, column: string): string =
  ## SQL for the `bike:` tags of the activity (a column), the column (`tag` or `folded`) of each in the order of their
  ## folded forms, between spaces ('' if none).
  "coalesce((select group_concat(" & column &
    ", ' ') from (select tag, folded from activity_tag where activity_id = " & activity &
    " and folded like '" & bikeKey & "%' order by folded)), '')"

func hasUnitSql(activity: string): string =
  ## SQL: that the activity (a column) says what recorded it.
  "exists (select 1 from activity_tag where activity_id = " & activity &
    " and folded like '" & unitKey & "%')"

proc missingOf*(st: Session, id: ActivityId): seq[Missing] {.raises: [StoreError].} =
  ## The kinds of sensor the activity lacks that every ride compared with it had (see above), in order of kind.
  let sql = sqlOf(
      "with me as (select a.id, a.start_epoch as t, f.user_id as u, " &
        bikesSql("a.id", "folded") & " as bikes, " & bikesSql("a.id", "tag") &
        " as shown, " & topSportSql("a.id") &
        " as sport from activity a join file f on f.id = a.file_id where a.id = :id and " &
        hasUnitSql("a.id") & "), " &
        "compared as (select b.id from activity b join file f on f.id = b.file_id, me where f.user_id = me.u " &
        "and b.start_epoch >= me.t - :expected and b.start_epoch < me.t and " &
        bikesSql("b.id", "folded") & " = me.bikes and " & topSportSql("b.id") &
        " = me.sport and " & hasUnitSql("b.id") & ") " & "select min(substr(t.tag, " &
        $(sensorKey.len + 1) &
        ")), me.shown, me.sport, (select count(*) from compared) as rides " &
        "from activity_tag t join compared c on c.id = t.activity_id, me where t.folded like '" &
        sensorKey &
        "%' and not exists (select 1 from activity_tag x where x.activity_id = me.id and x.folded = t.folded) " &
        "group by t.folded having count(distinct t.activity_id) = rides and rides >= :fewest order by t.folded"
    )
    .with("id", int64(id))
    .with("expected", expectedS)
    .with("fewest", minCompared)
  for r in st.db.query(tuple[sensor, bike, sport: string, rides: int], sql):
    result.add Missing(sensor: r.sensor, bike: r.bike, sport: r.sport, rides: r.rides)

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

func days(): int =
  expectedS div 86_400

func missingLine*(m: Missing): Line =
  ## A sensor missing from a ride, in red: "no bike_speed sensor, though each of the 9 cycling rides on bike:bowman in
  ## the 30 days before had one".
  ~"<bad no {m.sensor} sensor, though each of the {m.rides} {ridesText(m)} in the {days()} days before had one>"

func reportText*(m: Missing, starts: seq[string]): string =
  ## What an import says of the new rides that lack one kind of sensor, those of one group of rides compared (their
  ## days, in order): "no bike_speed sensor on 2024-11-29, though the cycling rides on bike:bowman in the 30 days before
  ## had one"; the latest `shownDays` days, and how many earlier.
  let shown = starts[max(0, starts.len - shownDays) .. ^1]
  var on = shown.join(", ")
  if starts.len > shown.len:
    on &= fmt" (and {count(starts.len - shown.len)} earlier)"
  fmt"no {m.sensor} sensor on {on}, though the {ridesText(m)} in the {days()} days before had one"

proc reportMissing(
    st: Session, ids: seq[ActivityId], ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## A line in red for each kind of sensor the new rides of a group lack, with their days.
  var gaps: OrderedTable[(string, string, string), (Missing, seq[UnixTime])]
  for id in ids:
    let missing = missingOf(st, id)
    if missing.len == 0:
      continue
    let t = UnixTime(
      st.db.scalar(int64, "select start_epoch from activity where id = :id", id = id)
    )
    for m in missing:
      gaps.mgetOrPut((m.bike.toLowerAscii, m.sport, m.sensor), (m, @[]))[1].add t
  let zone = local()
  for (m, ts) in gaps.values:
    let starts = ts.sorted.mapIt(it.toTime.inZone(zone).format("yyyy-MM-dd"))
    result.add StepReport(text: reportText(m, starts), style: styleName"bad")

let missingAfterImport* = AfterImport(
  run: reportMissing,
  failed: "the new activities could not be checked for missing sensors",
) ## after an import: the sensors its rides lack, said in red
