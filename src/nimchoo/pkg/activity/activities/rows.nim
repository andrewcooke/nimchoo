## The rows of a listing of activities, as the table and the calendar show them: what a row is made of, and reading
## them from a query (`activities` runs the queries, so it may read the tables of `importer` and `selection`).

import std/[options, sequtils, strutils, tables]
import ../../../core/[errors, ids]
import ../../library/lookup/lookup
import ../../library/time/time
import ../../resource/db/[sqltext, statement, store]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ../tags/sport
import ./[sorting, table]

{.push raises: [].}

func rowColumns*(verbose: bool, userId: UserId): Sql =
  ## What a row of the listing is made of (see table.nim); what is not recorded (or a place or name of '') is null.
  ## The path of the file (for `verbose`) is where it was last seen, else its name.
  sqlOf(
    "a.id as id, a.start_epoch as start_epoch, a.end_epoch as end_epoch, " & sportSql() &
      " as sport, " &
      # whether the user has it in their selection
      "a.id in "
  ) & selectedSql(userId) & (
    " as chosen, " & (
      if verbose:
      "coalesce((select min(path) from seen_file where file_id = f.id), f.name) as path, "
      else: "f.name as path, "
    ) &
    # where it started and what it is called (text made when it was imported: see names/activity.nim): in every listing
    "nullif(a.start_place, '') as pname, nullif(a.name, '') as aname, " & (
      # whether it has a start (said "no GPS" if not): -v only
      if verbose: "ST_Y(a.start_point) as slat, ST_X(a.start_point) as slon, "
      else: "null as slat, null as slon, "
    ) & (
      # its tags, as given, in the order of their folded forms: -v only
      if verbose:
        "coalesce((select group_concat(tag, ' ') from (select tag from activity_tag " &
          "where activity_id = a.id order by folded)), '') as tags"
      else:
        "'' as tags"
    )
  )

const rowFields* =
  "id, start_epoch, end_epoch, sport, chosen, path, pname, aname, slat, slon, tags"
  ## the columns of a row, in the order `readRows` reads them

proc figureOf*(
    st: Store, v: Value, id: ActivityId
): Option[float] {.raises: [StoreError].} =
  ## The figure of one activity for a value (none: it has none).
  st.db.scalar(
    Option[float],
    sqlOf("select (") & v.sql &
      sqlOf(") from activity a join file f on f.id = a.file_id where a.id = :figureOf")
      .with("figureOf", int64(id)),
  )

proc figures(
    st: Store, v: Value, query: Sql
): Table[int64, float] {.raises: [StoreError].} =
  ## The figures of a value for the activities a query of rows gives (those that have one).
  for (id, x) in st.db.query(
    tuple[id: int64, x: Option[float]],
    sqlOf("select a.id, (") & v.sql &
      ") from activity a join file f on f.id = a.file_id where a.id in (select id from (" &
      query & "))",
  ):
    if x.isSome:
      result[id] = x.get

proc readRows*(
    st: Store, query: Sql, columns: seq[Value]
): seq[ListRow] {.raises: [StoreError].} =
  ## The rows a query gives (the columns `rowFields`), as listed, with the figures of the values `columns`.
  let byValue = columns.mapIt(figures(st, it, query))
  for r in st.db.query(
    tuple[
      id, startT, endT: int64,
      sport: string,
      chosen: bool,
      path: string,
      place, name: Option[string],
      lat, lon: Option[float],
      tags: string,
    ],
    query,
  ):
    let (sport, subSport) = sportParts(r.sport)
    var figures: seq[Option[float]]
    for f in byValue:
      figures.add(
        if r.id in f:
          some(f.must(r.id))
        else:
          none(float)
      )
    result.add ListRow(
      id: ActivityId(r.id),
      startT: UnixTime(r.startT),
      endT: UnixTime(r.endT),
      sport: sport,
      subSport: subSport,
      figures: figures,
      selected: r.chosen,
      path: r.path,
      place: r.place,
      name: r.name,
      position: startText(r.lat, r.lon),
      tags: r.tags.splitWhitespace,
    )

proc activityCount*(st: Session): int {.raises: [StoreError].} =
  ## How many activities the user has.
  st.db.scalar(
    int,
    "select count(*) from activity a join file f on f.id = a.file_id where f.user_id = :userId",
    userId = st.userId,
  )

func orderedRows*(verbose: bool, userId: UserId, where: Sql, order: Sorting): Sql =
  ## The query of the rows (`rowFields`) of the activities `where` says (of `a`, `f`), the first of the order last: it is
  ## printed next to the prompt.
  sqlOf("select " & rowFields & " from (select ") & rowColumns(verbose, userId) &
    ", row_number() over (order by " & activityOrderSql(order) &
    ") as place from activity a join file f on f.id = a.file_id where " & where &
    ") order by place desc"

proc selectionRows*(
    st: Session, verbose: bool, order: Sorting, columns: seq[Value]
): seq[ListRow] {.raises: [StoreError].} =
  ## The activities in the user's selection, in the order, its first last, with the figures of `columns`.
  readRows(
    st,
    orderedRows(verbose, st.userId, "a.id in " & selectedSql(st.userId), order),
    columns,
  )
