## The places of a ride's figures among its rider's own, by period: all time, at the time, and the last twelve months
## (`standings`).  The figures are a package's, handed over as a query (`Ranked`): an effort's time on a segment, grouped
## by segment.  Worked out when they are wanted; nothing is stored, so a ride imported later changes them to what the
## data say.

import std/[options, times]
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]

{.push raises: [].}

type
  Better* = enum ## which figure is the better
    btLower ## the lower (a time)
    btHigher ## the higher (a distance)

  Ranked* = object ## figures to rank, from the package that knows them
    rows*: Sql
      ## every user's figures, as a query whose columns are `grp` (what a figure is ranked among: those of its group),
      ## `activity_id`, `at_epoch` (Unix seconds: when it happened) and `figure`
    better*: Better

  Period* = enum
    ## the figures a figure is ranked among, by when they happened, in the order shown (the names are the headings)
    pdAllTime = "all time" ## every one
    pdThen = "then" ## those up to its own (all time, as it was then)
    pdTwelveMonths = "12 months" ## in the twelve months up to now

  Place* = object ## where a figure ranks: 1 for the best; equal figures share a place
    rank*, total*: int

  Standing* = object
    ## a figure of a ride and its places among its rider's figures of the group
    group*: int64
    at*: float ## Unix seconds
    figure*: float
    places*: array[Period, Option[Place]]
      ## none for a period the figure is not in (only the twelve months: it is always in the others)

  StandingRow =
    tuple[
      group: int64,
      at, figure: float,
      betterAll, all, betterTwelve, twelve, betterThen, then: int,
    ]

func beats(b: Better): string =
  ## That the figure `o` is better than `e`, in SQL.
  case b
  of btLower: "o.figure < e.figure"
  of btHigher: "o.figure > e.figure"

proc standings*(
    st: Store, ranked: Ranked, ride: ActivityId, now: Time, zone: Timezone
): seq[Standing] {.raises: [StoreError].} =
  ## The figures of the ride, by group and then in the order they happened, each with its places among the figures of
  ## the ride's rider in its group (theirs, whoever asks): all time, the last twelve months (back from now, where the
  ## rider is: `zone`), and at the time.  One query for them all; a place is one more than the number of better figures.
  let twelveStart = (now.inZone(zone) - 1.years).toTime.toUnixFloat
  let better = beats(ranked.better)
  let q =
    sqlOf("with r as (") & ranked.rows &
    sqlOf(
      ")\nselect e.grp, e.at_epoch, e.figure, sum(" & better & "), count(*), sum(" &
        better &
        " and o.at_epoch >= :twelveStart), sum(o.at_epoch >= :twelveStart), sum(" &
        better & """ and o.at_epoch <= e.at_epoch), sum(o.at_epoch <= e.at_epoch)
         from r e
         join activity ea on ea.id = e.activity_id join file ef on ef.id = ea.file_id
         join r o on o.grp = e.grp
         join activity oa on oa.id = o.activity_id join file f on f.id = oa.file_id
        where e.activity_id = :ride and f.user_id = ef.user_id
        group by e.grp, e.at_epoch
        order by e.grp, e.at_epoch"""
    )
    .with("ride", ride)
    .with("twelveStart", twelveStart)
  for r in st.db.query(StandingRow, q):
    var s = Standing(group: r.group, at: r.at, figure: r.figure)
    s.places[pdAllTime] = some(Place(rank: r.betterAll + 1, total: r.all))
    s.places[pdThen] = some(Place(rank: r.betterThen + 1, total: r.then))
    if r.at >= twelveStart:
      s.places[pdTwelveMonths] = some(Place(rank: r.betterTwelve + 1, total: r.twelve))
    result.add s
