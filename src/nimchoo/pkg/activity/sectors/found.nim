## The sectors of a kind that criteria find (`nch climbs CRITERIA`, `--all`): one query, each criterion a condition on
## `sector` and the kind's table (the names are matched as they are shown, with their numbers, so those are found first:
## `byname.named`), and the kind's own criteria (a climb's category) conditions its command adds.  The retired sectors
## are searched only with `--retired`, and then only they; the selection may hold either.
##
## A value's range may be measured against another sector (`--gain previous~10%`): `previous` is the kind's selection,
## if it is one sector; `latest` the one ridden most recently of those the other criteria find (as an activity's
## `latest` is the newest of those that meet the others).

import std/[options, sequtils, strformat, strutils, tables]
import ../../../core/errors
import ../../library/geo/position
import ../../library/near/near
import ../../library/ui/units
import ../../resource/db/[distance, sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../reference/names/places
import ../../registry/subject/[sort, steps, values]
import ./[byname, chosen, display, kinds, match, shown, sorting]

{.push raises: [].}

type
  Ends* = tuple[start, finish: Position] ## where a sector starts and finishes

  SectorCriteria* = object
    ## which sectors: each criterion given narrows them (all of them, with `--invert`, widen)
    names*: seq[string] ## whose name holds any of these texts
    ends*: seq[Ends] ## that start and finish there, retired or not
    ridden*: bool ## that the selected activities rode
    start*: Option[Locus] ## that start near a point (`--from`)
    passes*: Option[Locus] ## whose line passes near a point (`--near`)
    radius*: Option[Distance] ## `--radius` (none: each its default)
    ranges*: seq[ValueRange] ## whose values are in these ranges (`--length 1km..`)
    retired*: bool ## search the retired sectors (else those not retired)
    invert*: bool ## those the others do NOT find

  Found* = object
    ids*: seq[int64] ## in the order asked for
    missing*: int ## how many of `ends` no sector has
    notes*: seq[string]
      ## what was taken for what was asked ("near -33.4200,-70.6100 (Providencia, ...), within 10km")

func given*(c: SectorCriteria): bool =
  ## Whether any criterion is given (none: every sector, `--all`).
  c.retired or c.names.len > 0 or c.ends.len > 0 or c.ridden or c.start.isSome or
    c.passes.isSome or c.ranges.len > 0

func startKm*(c: SectorCriteria): float =
  ## The radius of `--from`.
  startKm(c.radius)

func passKm*(c: SectorCriteria): float =
  ## The radius of `--near`.
  passKm(c.radius)

func placeCondition(passes: bool, lat, lon, km: float): Sql =
  ## The sectors whose line passes within `km` of the point (`passes`), or that start within it: the distance on the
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
  ## The condition of a value's range: as given, or (`around`: the figure of the sector it refers to) around that.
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
    st: Session, k: SectorKind, v: Value, id: int64
): Option[float] {.raises: [StoreError].} =
  ## A sector's figure for a value (none: it has none).
  st.db.scalar(
    Option[float],
    sqlOf("select (") & v.sql & sqlOf(") from ") & k.source &
      sqlOf(" where s.id = :figureOf").with("figureOf", id),
  )

func referenced(c: SectorCriteria, r: Referent): bool =
  c.ranges.anyIt(it.spread.byReference and it.spread.refers == r)

func nameOf(r: Referent): string =
  case r
  of rfLatest: "latest"
  of rfPrevious: "previous"

proc rangesOf(
    st: Session,
    k: SectorKind,
    c: SectorCriteria,
    r: Referent,
    referred: array[Referent, Option[int64]],
): seq[Sql] {.raises: [StoreError].} =
  ## The conditions of the ranges measured against the sector `r` stands for (found: `referred`).
  for v in c.ranges:
    if v.spread.byReference and v.spread.refers == r:
      let x = figureOf(st, k, v.value, referred[r].get)
      if x.isNone:
        raiseStore(fmt"the {nameOf(r)} {k.one} has no {v.value.name}")
      result.add rangeCondition(v, x)

func stateOf(c: SectorCriteria): Option[bool] =
  ## Whether those searched are retired, or not; none: either, as what `--ends` names is one sector whatever its state.
  if c.retired or c.ends.len == 0:
    some(c.retired)
  else:
    none(bool)

proc withEnds*(
    st: Session, k: SectorKind, ends: Ends
): Option[int64] {.raises: [StoreError].} =
  ## The sector of the kind that starts and finishes there: the nearest, at the end that is further off, within
  ## `gateRadius` (there may be another a little longer beside it).
  st.db.queryOne(
    int64,
    sqlOf(
      """select id from (select s.id, max(
          haversine_m(ST_X(StartPoint(s.route)), ST_Y(StartPoint(s.route)), :startLon, :startLat),
          haversine_m(ST_X(EndPoint(s.route)), ST_Y(EndPoint(s.route)), :finishLon, :finishLat)) as off from """
    )
      .with("startLon", ends.start.lon)
      .with("startLat", ends.start.lat)
      .with("finishLon", ends.finish.lon)
      .with("finishLat", ends.finish.lat) & k.source &
      sqlOf(") where off <= :within order by off, id limit 1").with(
        "within", gateRadius
      ),
  )

func searchOf(
    st: Session,
    k: SectorKind,
    conditions: seq[Sql],
    among: Among,
    retired: Option[bool],
    invert: bool,
): Sql =
  ## The sectors of the kind (retired, or not; none: either) among those `among` says that meet every condition (or,
  ## `invert`, do not).
  result = sqlOf("select s.id from ") & k.source & sqlOf(" where 1")
  if retired.isSome:
    result =
      result &
      sqlOf(" and s.retired = :searchRetired").with("searchRetired", ord(retired.get))
  case among
  of amEvery:
    discard
  of amSelection:
    result =
      result &
      sqlOf(
        " and s.id in (select sector_id from sector_selection where user_id = :among)"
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

proc foundOf*(
    st: Session,
    k: SectorKind,
    c: SectorCriteria,
    order: Sorting,
    own: seq[Sql] = @[],
    among = amEvery,
    also = false,
): Found {.raises: [StoreError].} =
  ## The sectors of the kind that the criteria find, with the kind's `own` conditions (over `s` and `c`), not retired
  ## (or with `--retired` only those), in the order; with none given, every sector not retired.  `among`: every sector
  ## of the kind, or only its selection (`--within`; `--invert` then means those of the selection the others do not
  ## find).  A place's name is the first of the places it may mean for which the other criteria find a sector (the
  ## usage's steps; names/places.nim): `--from` is chosen first, without `--near`, then `--near`.
  var conditions = own
  let names = shownNames(st)
  var referred: array[Referent, Option[int64]]
  if c.referenced(rfPrevious):
    let chosen = chosenOf(st, k)
    if chosen.len != 1:
      raiseStore(
        fmt"`previous` needs a {k.name} selection of exactly one {k.one}, and it has {chosen.len} (see `nch {k.name}`)"
      )
    referred[rfPrevious] = some(chosen[0])
    result.notes.add "previous: " & names.getOrDefault(chosen[0], notYetNamed)
  if c.names.len > 0:
    conditions.add sqlOf("s.id in (select value from json_each(:named))").with(
      "named", jsonList(named(st, k, c.names, c.retired))
    )
  if c.ends.len > 0:
    var there: seq[int64]
    for e in c.ends:
      let id = withEnds(st, k, e)
      if id.isSome:
        there.add id.get
      else:
        inc result.missing
    conditions.add sqlOf("s.id in (select value from json_each(:ended))").with(
      "ended", jsonList(there)
    )
  if c.ridden:
    conditions.add sqlOf(
      "exists (select 1 from effort e where e.sector_id = s.id and e.activity_id in "
    ) & selectedSql(st.userId) & ")"
  for r in c.ranges:
    if not r.spread.byReference:
      conditions.add rangeCondition(r, none(float))
  conditions.add rangesOf(st, k, c, rfPrevious, referred)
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
              k,
              before & @[placeCondition(passing, lat, lon, km)],
              among,
              c.stateOf,
              false,
            ) & ")",
        ) == 1
      let p = placeNamed(st, n.name, finds)
      (lat, lon) = (p.lat, p.lon)
      said = p.said
    result.notes.add nearNote(passes, lat, lon, said, km)
    conditions.add placeCondition(passes, lat, lon, km)
  if c.referenced(rfLatest):
    # (the sector ridden most recently of those the other criteria find)
    let latest = st.db.queryOne(
      int64,
      sqlOf("select s.id from ") & k.source & sqlOf(" where s.id in (") &
        searchOf(st, k, conditions, among, c.stateOf, false) &
        ") order by (select max(a.start_epoch) from effort e join activity a on a.id = e.activity_id where e.sector_id = s.id) desc nulls last, s.id limit 1",
    )
    if latest.isNone:
      raiseStore(
        fmt"`latest` is the {k.one} ridden most recently of those that meet the other criteria, and none does"
      )
    referred[rfLatest] = latest
    result.notes.add "latest: " & names.getOrDefault(latest.get, notYetNamed)
    conditions.add rangesOf(st, k, c, rfLatest, referred)
  var query = searchOf(st, k, conditions, among, c.stateOf, c.invert)
  if also:
    # (--also: the selection is added, after the criteria)
    query =
      sqlOf("select s.id from ") & k.source & sqlOf(" where (s.id in (") & query &
      sqlOf(
        ") or s.id in (select sector_id from sector_selection where user_id = :alsoOwner))"
      )
      .with("alsoOwner", st.userId)
  result.ids = st.db.query(
    int64,
    sqlOf("select s.id from ") & k.source & sqlOf(" where s.id in (") & query &
      ") order by " & orderSql(k, order),
  )
