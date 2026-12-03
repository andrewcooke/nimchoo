## The rides over segments and their ranks: a user's attempts on each segment, ranked among their own, and each person's
## best, ranked among the people; and the places of a ride's efforts by period, and when they happened (`standings`).
## Worked out when they are wanted, from the efforts; nothing is stored, so a ride imported later changes them to what the
## data say.  All the attempts count, those of the selected rides and the others (which segments are wanted is the
## caller's choice).

import std/[options, tables, times]
import ../../core/errors
import ../db/[sqltext, statement, store]
import ../fit/time
import ../importer/[active, describe]
import ../selection/selection
import ../tags/sport
import ../user/session

{.push raises: [].}

type
  Attempt* = object ## One pass of the user over a segment.
    activityId*: ActivityId
    activity*: ActivityInfo
    elapsed*: float ## seconds, gate to gate
    rank*, total*: int ## the personal rank: 1 for the fastest of the user's own attempts
    selected*: bool ## the ride is one of the selected activities

  Rider* = object ## A person's best time on a segment.
    user*: string
    elapsed*: float
    startT*: int64 ## when the ride began (Unix seconds)
    rank*, total*: int ## the leaderboard rank: 1 for the fastest person
    me*: bool

  AttemptRow =
    tuple[
      segmentId, activityId, startT: int64,
      sport: string,
      distanceM: Option[float],
      activeS: float,
      place, name: Option[string],
      elapsed: float,
      selected: bool,
      rank, total: int,
    ]
  BestRow =
    tuple[
      segmentId, userId: int64,
      user: string,
      elapsed: float,
      startT: int64,
      rank, total: int,
    ]

proc attemptsOn*(
    st: Session, ids: seq[int64]
): Table[int64, seq[Attempt]] {.raises: [StoreError].} =
  ## The user's attempts on each of the segments (one with none is absent), oldest first.  One query for all of them; the
  ## ranks are the database's (`rank()`: equal times share a rank, the next is one plus the number of faster times).
  for r in st.db.query(
    AttemptRow,
    sqlOf(
      "select e.segment_id, a.id, a.start_epoch, " & sportSql() & ", a.distance_m, " &
        activeSql() & """,
              nullif(a.start_place, ''), nullif(a.name, ''), e.elapsed_s,
              a.id in """
    ) & selectedSql(st.userId) &
      sqlOf(
        """,
              rank() over (partition by e.segment_id order by e.elapsed_s),
              count(*) over (partition by e.segment_id)
         from effort e join activity a on a.id = e.activity_id join file f on f.id = a.file_id
        where e.segment_id in (select value from json_each(:ids)) and f.user_id = :userId
        order by e.segment_id, a.start_epoch, e.start_epoch"""
      )
      .with("userId", st.userId)
      .with("ids", jsonList(ids)),
  ):
    let (sport, subSport) = sportParts(r.sport)
    let info = ActivityInfo(
      startT: UnixTime(r.startT),
      sport: sport,
      subSport: subSport,
      distanceM: r.distanceM,
      activeS: r.activeS,
      place: r.place,
      name: r.name,
    )
    result.mgetOrPut(r.segmentId, @[]).add Attempt(
      activityId: ActivityId(r.activityId),
      activity: info,
      elapsed: r.elapsed,
      selected: r.selected,
      rank: r.rank,
      total: r.total,
    )

proc ridersOn*(
    st: Session, ids: seq[int64]
): Table[int64, seq[Rider]] {.raises: [StoreError].} =
  ## Each person's best on each of the segments (one nobody rode is absent), the fastest first: the fastest time, the
  ## earlier ride if two are equal; then the people ranked by it.
  for r in st.db.query(
    BestRow,
    """with each as (
         select e.segment_id, f.user_id, u.name, e.elapsed_s, a.start_epoch,
                row_number() over (partition by e.segment_id, f.user_id order by e.elapsed_s, a.start_epoch) as n
           from effort e join activity a on a.id = e.activity_id join file f on f.id = a.file_id
           join user u on u.id = f.user_id
          where e.segment_id in (select value from json_each(:ids))),
       best as (select * from each where n = 1)
       select segment_id, user_id, name, elapsed_s, start_epoch,
              rank() over (partition by segment_id order by elapsed_s),
              count(*) over (partition by segment_id)
         from best order by segment_id, elapsed_s, start_epoch, user_id""",
    ids = jsonList(ids),
  ):
    result.mgetOrPut(r.segmentId, @[]).add Rider(
      user: r.user,
      elapsed: r.elapsed,
      startT: r.startT,
      rank: r.rank,
      total: r.total,
      me: r.userId == int64(st.userId),
    )

type
  Period* = enum ## the efforts an effort is ranked among, by when they happened
    pdAllTime ## every one
    pdThisYear ## since the first of January, where the user is
    pdTwelveMonths ## in the twelve months up to now

  Place* = object ## where an effort ranks: 1 for the fastest; equal times share a place
    rank*, total*: int

  Standing* = object
    ## an effort of a ride and its places among its rider's efforts on the segment
    segment*: int64
    startT*: float ## Unix seconds, at the start gate
    elapsed*: float
    places*: array[Period, Option[Place]] ## now; none for a period the effort is not in
    atTheTime*: Place ## among the efforts up to its own (all time, as it was then)

  StandingRow =
    tuple[
      segment: int64,
      startT, elapsed: float,
      fasterAll, all, fasterYear, year, fasterTwelve, twelve, fasterThen, then: int,
    ]

proc standings*(
    st: Store, ride: ActivityId, now: Time, zone: Timezone
): seq[Standing] {.raises: [StoreError].} =
  ## The efforts of the ride, by segment and then in the order ridden, each with its places among the efforts of the
  ## ride's rider on the segment (theirs, whoever asks): all time, this year and the last twelve months (where the rider
  ## is: `zone`), and at the time.  One query for them all; a place is one more than the number of faster efforts.
  let here = now.inZone(zone)
  let yearStart = dateTime(here.year, mJan, 1, zone = zone).toTime.toUnixFloat
  let twelveStart = (here - 1.years).toTime.toUnixFloat
  for r in st.db.query(
    StandingRow,
    """select e.segment_id, e.start_epoch, e.elapsed_s,
              sum(o.elapsed_s < e.elapsed_s), count(*),
              sum(o.elapsed_s < e.elapsed_s and o.start_epoch >= :yearStart),
              sum(o.start_epoch >= :yearStart),
              sum(o.elapsed_s < e.elapsed_s and o.start_epoch >= :twelveStart),
              sum(o.start_epoch >= :twelveStart),
              sum(o.elapsed_s < e.elapsed_s and o.start_epoch <= e.start_epoch),
              sum(o.start_epoch <= e.start_epoch)
         from effort e
         join activity ea on ea.id = e.activity_id join file ef on ef.id = ea.file_id
         join effort o on o.segment_id = e.segment_id
         join activity oa on oa.id = o.activity_id join file f on f.id = oa.file_id
        where e.activity_id = :ride and f.user_id = ef.user_id
        group by e.segment_id, e.start_epoch
        order by e.segment_id, e.start_epoch""",
    ride = ride,
    yearStart = yearStart,
    twelveStart = twelveStart,
  ):
    var s = Standing(
      segment: r.segment,
      startT: r.startT,
      elapsed: r.elapsed,
      atTheTime: Place(rank: r.fasterThen + 1, total: r.then),
    )
    s.places[pdAllTime] = some(Place(rank: r.fasterAll + 1, total: r.all))
    if r.startT >= yearStart:
      s.places[pdThisYear] = some(Place(rank: r.fasterYear + 1, total: r.year))
    if r.startT >= twelveStart:
      s.places[pdTwelveMonths] = some(Place(rank: r.fasterTwelve + 1, total: r.twelve))
    result.add s
