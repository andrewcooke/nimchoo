## The places of a ride's figures among its rider's own, by period: all time and the last twelve months, looking back
## from today and from the figure.  The figures are a package's, handed over as a query, of one of two kinds: figures in
## groups (`Ranked`: an effort's time, grouped by sector; a best time, by target), each with its places (`standings`: a
## ride's; `standingsIn`: a rider's in one group), and a figure of the whole ride (`RideFigure`: its distance), with its
## places (`places`) and the rider's total up to it (`totals`: a total of figures of different groups would mean
## nothing).  Worked out when they are wanted; nothing is stored, so a ride imported later changes them to what the data
## say.

import std/[options, times]
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ../tags/sport

{.push raises: [].}

type
  Better* = enum ## which figure is the better
    btLower ## the lower (a time)
    btHigher ## the higher (a distance)

  Ranked*[G] = object ## figures to rank, from the package that knows them
    rows*: Sql
      ## every user's figures, as a query whose columns are `grp` (what a figure is ranked among: those of its group, a
      ## `G`), `activity_id`, `at_epoch` (Unix seconds: when it happened) and `figure`.  Let `grp` be a column with an
      ## index (a figure is compared with its group's), not worked out: the query then looks up the group, not every
      ## row.
    better*: Better

  RideFigure* = object
    ## a figure of the whole ride, at most one a ride, from the package that knows it
    rows*: Sql
      ## every user's figures, as a query whose columns are `activity_id`, `at_epoch` (Unix seconds: when it happened)
      ## and `figure`, with no row for a ride that has none
    better*: Better

  Period* = enum
    ## the figures a figure is ranked among, by when they happened, in the order shown (the names are the headings):
    ## looking back from the figure itself (as it stood then), then from today
    pdThen = "..all" ## those up to it
    pdThenTwelveMonths = "..12m" ## in the twelve months up to it
    pdAllTime = "all" ## every one
    pdTwelveMonths = "12m" ## in the twelve months up to today (365 days)

  Place* = object ## where a figure ranks: 1 for the best; equal figures share a place
    rank*, total*: int

  Standing*[G] = object
    ## a figure of a ride and its places among its rider's figures of the group
    group*: G
    ride*: ActivityId ## the ride it is of
    at*: float
      ## Unix seconds, as stored (a fraction for an effort: two in one second are two), to tell figures of a group apart
    figure*: float
    places*: array[Period, Option[Place]]
      ## none for a period the figure is not in (only the twelve months up to today: it is in the others)

  StandingRow[G] =
    tuple[
      group: G,
      ride: int64,
      at, figure: float,
      period: int,
      within: bool,
      better, total: int,
    ]

const twelveMonthsS = 365 * 86400
  ## the twelve months of a period, in seconds: always 365 days, a leap year or not

func yearBefore(at: string): string =
  ## SQL for the instant twelve months (`twelveMonthsS`) before `at` (Unix seconds, a column or a `:name`).
  "(" & at & " - " & $twelveMonthsS & ")"

func counts*(p: Period, o, e, now: float): bool =
  ## Whether a figure at `o` (Unix seconds) is among those a figure at `e` is ranked among in the period, today being
  ## `now`; whether `e` itself has a place there is `counts(p, e, e, now)`.  The rule of `among` and `within`, for
  ## figures already in hand (a test checks that they agree).
  case p
  of pdAllTime:
    true
  of pdTwelveMonths:
    o >= now - float(twelveMonthsS)
  of pdThen:
    o <= e
  of pdThenTwelveMonths:
    o <= e and o >= e - float(twelveMonthsS)

func among(p: Period): string =
  ## SQL: that the figure `o` is among those that the figure `e` is ranked among in the period (`counts`).
  case p
  of pdAllTime:
    "1"
  of pdTwelveMonths:
    "o.at_epoch >= " & yearBefore(":now")
  of pdThen:
    "o.at_epoch <= e.at_epoch"
  of pdThenTwelveMonths:
    "o.at_epoch <= e.at_epoch and o.at_epoch >= " & yearBefore("e.at_epoch")

func within(p: Period): string =
  ## SQL: that the figure `e` is in the period, and so has a place there (`counts(p, e, e, now)`).
  case p
  of pdAllTime, pdThen, pdThenTwelveMonths:
    "1"
  of pdTwelveMonths:
    "e.at_epoch >= " & yearBefore(":now")

func byPeriod(
    f: proc(p: Period): string {.noSideEffect, nimcall, raises: [].}
): string =
  ## SQL: `f` of the period numbered `p.n`.
  result = "case p.n"
  for p in Period:
    result.add " when " & $ord(p) & " then (" & f(p) & ")"
  result.add " end"

func periods(): string =
  ## SQL: a row for each period, its number `n`.
  for p in Period:
    if p > Period.low:
      result.add " union all "
    result.add "select " & $ord(p) & " as n"

func beats(b: Better): string =
  ## That the figure `o` is better than `e`, in SQL.
  case b
  of btLower: "o.figure < e.figure"
  of btHigher: "o.figure > e.figure"

func better(p: Period): string =
  ## The column of `placed` that counts the better figures of the period.
  "better" & $ord(p)

func total(p: Period): string =
  ## The column of `placed` that counts the figures of the period.
  "total" & $ord(p)

proc standingsWhere[G](
    st: Store, ranked: Ranked[G], groups, which, order: string, bound: Sql, now: Time
): seq[Standing[G]] {.raises: [StoreError].} =
  ## The figures `e` that `which` (SQL) picks, in the `order` (SQL, before the period), each with its places (`Period`)
  ## among the figures of its rider in its group, of rides of the same sport (the same first part of the `sport:` tag:
  ## road and mountain are both cycling).  One query for them all; a place is one more than the number of better
  ## figures.  `groups` (SQL) says which figures `r` are in the groups wanted.  Each figure is compared with all of its
  ## group, so the group is gathered first (`g`), the rider and the sport of each worked out once, not for each pair;
  ## and the comparisons are made once for all the periods (`placed`).  `bound` carries the values that `which` and
  ## `groups` name.
  var counted: string
  for p in Period:
    counted.add ", sum((" & among(p) & ") and " & beats(ranked.better) & ") as " &
      p.better & ", sum(" & among(p) & ") as " & p.total
  let q =
    sqlOf("with r as (") & ranked.rows &
    sqlOf(
      "), g as materialized (select r.grp, r.activity_id, r.at_epoch, r.figure, f.user_id, " &
        topSportSql() & """ as sport
         from r join activity a on a.id = r.activity_id join file f on f.id = a.file_id
         where """ &
        groups &
        "), placed as materialized (select e.grp, e.activity_id, e.at_epoch, e.figure" &
        counted & """
         from g e join g o on o.grp = e.grp and o.user_id = e.user_id and o.sport = e.sport
         where """ &
        which & """ group by e.grp, e.activity_id, e.at_epoch)
        select e.grp, e.activity_id, e.at_epoch, e.figure, p.n, """ &
        byPeriod(within) & ", " & byPeriod(better) & ", " & byPeriod(total) &
        " from placed e join (" & periods() & ") p order by " & order &
        ", e.activity_id, p.n"
    ) & bound
  for r in st.db.query(StandingRow[G], q.with("now", now.toUnixFloat)):
    # (two rides may have a figure that began at once: one recorded by two devices)
    if result.len == 0 or result[^1].group != r.group or result[^1].at != r.at or
        result[^1].ride != ActivityId(r.ride):
      result.add Standing[G](
        group: r.group, ride: ActivityId(r.ride), at: r.at, figure: r.figure
      )
    if r.within:
      result[^1].places[Period(r.period)] =
        some(Place(rank: r.better + 1, total: r.total))

proc standings*[G](
    st: Store, ranked: Ranked[G], ride: ActivityId, now: Time
): seq[Standing[G]] {.raises: [StoreError].} =
  ## The figures of the ride, by group and then in the order they happened, each with its places (`Period`) among the
  ## figures of the ride's rider in its group (theirs, whoever asks), of rides of the same sport.
  standingsWhere(
    st,
    ranked,
    "r.grp in (select grp from r where activity_id = :ride)",
    "e.activity_id = :ride",
    "e.grp, e.at_epoch",
    sqlOf("").with("ride", ride),
    now,
  )

proc standingsIn*[G](
    st: Store, ranked: Ranked[G], group: G, user: UserId, now: Time
): seq[Standing[G]] {.raises: [StoreError].} =
  ## The user's figures in the group, the best first (of equal figures, the earlier), each with its places as
  ## `standings` gives them.
  let best =
    case ranked.better
    of btLower: "e.figure"
    of btHigher: "e.figure desc"
  standingsWhere(
    st,
    ranked,
    "r.grp = :group and f.user_id = :user",
    "1",
    best & ", e.at_epoch",
    sqlOf("").with("group", group).with("user", user),
    now,
  )

proc totals*(
    st: Store, f: RideFigure, ride: ActivityId, now: Time
): array[Period, Option[float]] {.raises: [StoreError].} =
  ## The figures added up, in each period as the ride's places count them (looking back from today, or
  ## from the ride: its own included), among those of the ride's rider of rides of its sport; none where there are none.
  let q =
    sqlOf("with r as (") & f.rows &
    sqlOf(
      "), e as (select id as activity_id, start_epoch as at_epoch from activity where id = :ride)\n" &
        "select p.n, sum(case when " & byPeriod(among) & " then o.figure end)\n" &
        """from e
         join activity ea on ea.id = e.activity_id join file ef on ef.id = ea.file_id
         join r o
         join activity oa on oa.id = o.activity_id join file f on f.id = oa.file_id
         join (""" &
        periods() & ") p\n" & "where f.user_id = ef.user_id and " & topSportSql("oa.id") &
        " = " & topSportSql("ea.id") & "\ngroup by p.n"
    )
    .with("ride", ride)
    .with("now", now.toUnixFloat)
  for (n, total) in st.db.query((int, Option[float]), q):
    result[Period(n)] = total

func grouped(f: RideFigure): Ranked[int64] =
  ## The figures as one group, to be ranked as any other.
  Ranked[int64](
    rows:
      sqlOf("select 0 as grp, activity_id, at_epoch, figure from (") & f.rows &
      sqlOf(")"),
    better: f.better,
  )

proc standing*(
    st: Store, f: RideFigure, ride: ActivityId, now: Time
): Option[Standing[int64]] {.raises: [StoreError].} =
  ## The ride's figure and its places (as `standings`), none if it has none.
  let s = standings(st, grouped(f), ride, now)
  if s.len > 0:
    some(s[0])
  else:
    none(Standing[int64])
