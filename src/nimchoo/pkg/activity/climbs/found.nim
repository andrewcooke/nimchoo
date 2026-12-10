## The climbs that criteria find (`nch climbs CRITERIA`, `--all`): one query, each criterion a condition on `segment` (the names
## are matched as they are shown, with their numbers, so those are found first: `attempts.namedClimbs`).  The retired
## climbs are searched only with `--retired`, and then only they; the climbs selection may hold either.
##
## A value's range may be measured against another climb (`--gain previous~10%`): `previous` is the climbs selection,
## if it is one climb; `latest` the climb ridden most recently of those the other criteria find (as an activity's
## `latest` is the newest of those that meet the others).

import std/[algorithm, json, options, sequtils, sets, strformat, strutils, tables]
import ../../../core/errors
import ../../library/near/near
import ../../resource/db/[distance, sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../reference/names/places
import ../../registry/subject/[sort, subjects, values]
import ../segments/[display, overlap, shown]
import ./[attempts, params, sorting]

{.push raises: [].}

type Found* = object
  ids*: seq[int64] ## in the order asked for
  notes*: seq[string]
    ## what was taken for what was asked ("near -33.4200,-70.6100 (Providencia, ...), within 10km")

func placeCondition(passes: bool, lat, lon, km: float): Sql =
  ## The climbs whose line passes within `km` of the point (`passes`), or that start within it: the distance on the
  ## ellipsoid, in metres.
  if passes:
    withinSql("CastToXY(s.route)", "pass", lat, km * 1000.0)
      .with("passLon", lon)
      .with("passLat", lat)
      .with("passM", km * 1000.0)
  else:
    sqlOf(
      """ST_Distance(MakePoint(ST_X(StartPoint(s.route)), ST_Y(StartPoint(s.route)), 4326),
                     MakePoint(:startLon, :startLat, 4326), 1) <= :startM"""
    )
      .with("startLon", lon)
      .with("startLat", lat)
      .with("startM", km * 1000.0)

func rangeCondition(r: ValueRange, around: Option[float]): Sql =
  ## The condition of a value's range: as given, or (`around`: the figure of the climb it refers to) around that.
  let range =
    if r.spread.byReference:
      ranges.around(around.get, r.spread.tol)
    else:
      r.spread.range
  sqlOf("1") &
    rangeSql(
      r.value.sql, "range" & r.value.name.filterIt(it.isAlphaNumeric).join, range
    )

proc figureOf(
    st: Session, v: Value, id: int64
): Option[float] {.raises: [StoreError].} =
  ## A climb's figure for a value (none: it has none).
  st.db.scalar(
    Option[float],
    sqlOf("select (") & v.sql &
      sqlOf(
        ") from segment s join climb c on c.segment_id = s.id where s.id = :figureOf"
      )
      .with("figureOf", id),
  )

func referenced(c: ClimbCriteria, r: Referent): bool =
  c.ranges.anyIt(it.spread.byReference and it.spread.refers == r)

func nameOf(r: Referent): string =
  case r
  of rfLatest: "latest"
  of rfPrevious: "previous"

proc rangesOf(
    st: Session, c: ClimbCriteria, r: Referent, referred: array[Referent, Option[int64]]
): seq[Sql] {.raises: [StoreError].} =
  ## The conditions of the ranges measured against the climb `r` stands for (found: `referred`).
  for v in c.ranges:
    if v.spread.byReference and v.spread.refers == r:
      let x = figureOf(st, v.value, referred[r].get)
      if x.isNone:
        raiseStore(fmt"the {nameOf(r)} climb has no {v.value.name}")
      result.add rangeCondition(v, x)

func searchOf(
    st: Session, conditions: seq[Sql], among: Among, retired, invert: bool
): Sql =
  ## The climbs (retired, or not) among those `among` says that meet every condition (or, `invert`, do not).
  result = sqlOf(
      "select s.id from segment s join climb c on c.segment_id = s.id where s.retired = :searchRetired"
    )
    .with("searchRetired", ord(retired))
  case among
  of amEvery:
    discard
  of amSelection:
    result =
      result &
      sqlOf(
        " and s.id in (select segment_id from climb_selection where user_id = :among)"
      )
      .with("among", st.userId)
  if conditions.len > 0:
    var joined = conditions[0]
    for k in 1 .. conditions.high:
      joined = joined & " and " & conditions[k]
    result =
      if invert:
        result & " and not coalesce((" & joined & "), 0)"
      else:
        result & " and (" & joined & ")"

proc copyPairs*(st: Session): seq[tuple[a, b: int64]] {.raises: [StoreError].} =
  ## The pairs of climbs that are near copies (`overlap.nearCopies`), but those marked as not duplicates (`--distinct`).
  let marked =
    st.db.query(tuple[a, b: int64], "select lo_id, hi_id from climb_distinct").toHashSet
  for p in nearCopies(st):
    if p notin marked:
      result.add p

proc duplicateClimbs(st: Session, retired: bool): seq[int64] {.raises: [StoreError].} =
  ## The climbs that are near copies of another (`copyPairs`), among the retired climbs or among the others:
  ## retiring one of two near copies leaves the other a duplicate of nothing.
  let state = st.db.query(
    int64, "select id from segment where retired = :retired", retired = ord(retired)
  ).toHashSet
  var found = initHashSet[int64]()
  for (a, b) in copyPairs(st):
    if a in state and b in state:
      found.incl a
      found.incl b
  found.toSeq.sorted

proc groupedByCopies*(
    st: Session, ids: seq[int64]
): seq[int64] {.raises: [StoreError].} =
  ## The climbs `ids` with each group of near copies together (a climb that is a near copy of one of a group joins it):
  ## the groups in the order of their first climb, each in the order of `ids`.
  var group = initTable[int64, int64]() # a climb's group, named by one of its climbs
  for id in ids:
    group[id] = id
  proc root(id: int64): int64 =
    result = id
    while group.getOrDefault(result, result) != result:
      result = group.getOrDefault(result, result)

  for (a, b) in copyPairs(st):
    if a in group and b in group:
      group[root(b)] = root(a)
  var order: seq[int64] # the groups, in the order of their first climb
  var members = initTable[int64, seq[int64]]()
  for id in ids:
    let r = root(id)
    if r notin members:
      order.add r
    members.mgetOrPut(r, @[]).add id
  for r in order:
    result.add members.getOrDefault(r)

proc foundClimbs*(
    st: Session,
    c: ClimbCriteria,
    among = amEvery,
    also = false,
    order: Sorting = defaultClimbOrder,
): Found {.raises: [StoreError].} =
  ## The climbs that the criteria find (not retired, or with `--retired` only those), in the order; with none given, every
  ## climb not retired.  `among`: every
  ## climb, or only the climbs selection (`--within`; `--invert` then means those of the selection the others do not find).
  ## A place's name is the first of the places it may mean for which the other criteria find a climb (the usage's steps;
  ## names/places.nim): `--from` is chosen first, without `--near`, then `--near`.
  var conditions: seq[Sql]
  let names = shownNames(st)
  var referred: array[Referent, Option[int64]]
  if c.referenced(rfPrevious):
    let chosen = st.db.query(
      int64,
      "select segment_id from climb_selection where user_id = :userId",
      userId = st.userId,
    )
    if chosen.len != 1:
      raiseStore(
        fmt"`previous` needs a climbs selection of exactly one climb, and it has {chosen.len} (see `nch climbs`)"
      )
    referred[rfPrevious] = some(chosen[0])
    result.notes.add "previous: " & names.getOrDefault(chosen[0], unnamed)
  if c.duplicates:
    conditions.add sqlOf("s.id in (select value from json_each(:duplicates))").with(
      "duplicates", jsonList(duplicateClimbs(st, c.retired))
    )
  if c.names.len > 0:
    conditions.add sqlOf("s.id in (select value from json_each(:named))").with(
      "named", jsonList(namedClimbs(st, c.names, c.retired))
    )
  if c.ridden:
    conditions.add sqlOf(
      "exists (select 1 from effort e where e.segment_id = s.id and e.activity_id in "
    ) & selectedSql(st.userId) & ")"
  if c.categories.len > 0:
    conditions.add sqlOf("c.category in (select value from json_each(:categories))")
      .with("categories", $(%c.categories))
  for r in c.ranges:
    if not r.spread.byReference:
      conditions.add rangeCondition(r, none(float))
  conditions.add rangesOf(st, c, rfPrevious, referred)
  for (near, passes) in [(c.start, false), (c.passes, true)]:
    if near.isNone:
      continue
    let n = near.get
    let km = if passes: c.passKm else: c.startKm
    var (lat, lon) = (0.0, 0.0)
    var said = ""
    case n.kind
    of loPoint:
      (lat, lon) = (n.at.lat, n.at.lon)
    of loName:
      let before = conditions
      let passing = passes # (a copy: the loop's own cannot be captured)
      let finds = proc(lat, lon: float): bool {.closure, raises: [StoreError].} =
        st.db.scalar(
          int,
          sqlOf("select exists (") &
            searchOf(
              st,
              before & @[placeCondition(passing, lat, lon, km)],
              among,
              c.retired,
              false,
            ) & ")",
        ) == 1
      let p = placeNamed(st, n.name, finds)
      (lat, lon) = (p.lat, p.lon)
      said = p.said
    result.notes.add nearNote(passes, lat, lon, said, km)
    conditions.add placeCondition(passes, lat, lon, km)
  if c.referenced(rfLatest):
    # (the climb ridden most recently of those the other criteria find)
    let latest = st.db.queryOne(
      int64,
      sqlOf(
        "select s.id from segment s join climb c on c.segment_id = s.id where s.id in ("
      ) & searchOf(st, conditions, among, c.retired, false) &
        ") order by (select max(a.start_epoch) from effort e join activity a on a.id = e.activity_id where e.segment_id = s.id) desc nulls last, s.id limit 1",
    )
    if latest.isNone:
      raiseStore(
        "`latest` is the climb ridden most recently of those that meet the other criteria, and none does"
      )
    referred[rfLatest] = latest
    result.notes.add "latest: " & names.getOrDefault(latest.get, unnamed)
    conditions.add rangesOf(st, c, rfLatest, referred)
  var query = searchOf(st, conditions, among, c.retired, c.invert)
  if also:
    # (--also: the climbs selection is added, after the criteria)
    query =
      sqlOf(
        "select s.id from segment s join climb c on c.segment_id = s.id where (s.id in ("
      ) & query &
      sqlOf(
        ") or s.id in (select segment_id from climb_selection where user_id = :alsoOwner))"
      )
      .with("alsoOwner", st.userId)
  result.ids = st.db.query(
    int64,
    sqlOf(
      "select s.id from segment s join climb c on c.segment_id = s.id where s.id in ("
    ) & query & ") order by " & climbOrderSql(order),
  )
