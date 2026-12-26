## The rides over sectors and their ranks, for the climbs' listing: a user's attempts on each sector, and the bests and
## places of the selected best by period (`periodsOf`).  (The places of each effort by period are `ranks`', from the
## efforts' times, `effortTimes`: `summarysection.nim`, `attemptsection.nim`.)  Worked out when they are wanted, from
## the efforts; nothing is stored, so a ride imported later changes them to what the data say.  All the attempts count,
## those of the selected rides and the others (which sectors are wanted is the caller's choice).

import std/[options, tables]
import ../../../core/errors
import ../../library/fold/fold
import ../../library/time/time
from ../../library/ui/laidout import Extent
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/describe
import ../../spine/selection/selection
import ../../spine/user/session
import ../ranks/ranks
import ../tags/sport

{.push raises: [].}

const effortTimes* = Ranked[int64](
  rows: sqlOf(
    "select sector_id as grp, activity_id, start_epoch as at_epoch, elapsed_s as figure from effort"
  ),
  better: btLower,
)
  ## the efforts' times, ranked among those on the same sector (`ranks`: the places of the summaries)

type
  Attempt* = object ## One pass of the user over a sector.
    activityId*: ActivityId
    activity*: ActivityInfo
    elapsed*: float ## seconds, gate to gate
    at*: float ## when the effort began (Unix seconds)
    selected*: bool ## the ride is one of the selected activities

  AttemptRow =
    tuple[
      sectorId, activityId, startT, endT: int64,
      sport: string,
      place, name: Option[string],
      elapsed, at: float,
      selected: bool,
    ]

func extent*(a: Attempt): Extent =
  ## When it was ridden, as its row says it to the window.
  Extent(start: a.at, finish: a.at + a.elapsed)

proc attemptsOn*(
    st: Session, ids: seq[int64]
): Table[int64, seq[Attempt]] {.raises: [StoreError].} =
  ## The user's attempts on each of the sectors (one with none is absent), oldest first.  One query for all of them.
  for r in st.db.query(
    AttemptRow,
    sqlOf(
      "select e.sector_id, a.id, a.start_epoch, a.end_epoch, " & sportSql() & """,
              nullif(a.start_place, ''), nullif(a.name, ''), e.elapsed_s, e.start_epoch,
              a.id in """
    ) & selectedSql(st.userId) &
      sqlOf(
        """
         from effort e join activity a on a.id = e.activity_id join file f on f.id = a.file_id
        where e.sector_id in (select value from json_each(:ids)) and f.user_id = :userId
        order by e.sector_id, a.start_epoch, e.start_epoch"""
      )
      .with("userId", st.userId)
      .with("ids", jsonList(ids)),
  ):
    let (sport, subSport) = sportParts(r.sport)
    let info = ActivityInfo(
      startT: UnixTime(r.startT),
      endT: UnixTime(r.endT),
      sport: sport,
      subSport: subSport,
      place: r.place,
      name: r.name,
    )
    result.mgetOrPut(r.sectorId, @[]).add Attempt(
      activityId: ActivityId(r.activityId),
      activity: info,
      elapsed: r.elapsed,
      at: r.at,
      selected: r.selected,
    )

type
  PeriodBest* = object
    ## the best attempt of a period, and the place there of the selected best
    best*: Option[Attempt]
    place*: Option[Place]

  Periods* = object ## the user's attempts on a sector by period (`ranks.Period`)
    chosen*: Option[Attempt]
      ## the best of the selected rides' attempts: what the places are of, and what `..all` and `..12m` look back from
    periods*: array[Period, PeriodBest]

func faster(a, b: Attempt): bool =
  ## The faster; of equal times, the earlier.
  a.elapsed < b.elapsed or (a.elapsed == b.elapsed and a.at < b.at)

func periodsOf*(attempts: seq[Attempt], now: float): Periods =
  ## The best of the selected attempts, and in each period the best attempt and the place of the selected best, as
  ## `ranks` places a ride's efforts: among the attempts of the same sport as the selected best (with none selected,
  ## every attempt), a place one more than the number of faster ones.  The periods that look back from the selected best
  ## (`..all`, `..12m`) are empty with none selected; a place is none where the selected best is not in the period.
  for a in attempts:
    if a.selected and (result.chosen.isNone or faster(a, result.chosen.get)):
      result.chosen = some(a)
  let sport = result.chosen.map(
    proc(c: Attempt): string =
      foldText(c.activity.sport)
  )
  for p in Period:
    if p in {pdThen, pdThenTwelveMonths} and result.chosen.isNone:
      continue
    let e = result.chosen
      .map(
        proc(c: Attempt): float =
          c.at
      )
      .get(now)
    var better, total = 0
    for a in attempts:
      if sport.isSome and foldText(a.activity.sport) != sport.get:
        continue
      if not counts(p, a.at, e, now):
        continue
      inc total
      if result.periods[p].best.isNone or faster(a, result.periods[p].best.get):
        result.periods[p].best = some(a)
      if result.chosen.isSome and a.elapsed < result.chosen.get.elapsed:
        inc better
    if result.chosen.isSome and counts(p, e, e, now):
      result.periods[p].place = some(Place(rank: better + 1, total: total))
