## The rows of a listing of activities, as the table and the calendar show them: what a row is made of, and reading
## them from a query (`activities` runs the queries, so it may read the tables of `importer` and `selection`).

import std/[options, sequtils, strutils, tables]
import ../../../core/[errors, ids]
import ../../library/time/time
import ../../resource/db/[sqltext, statement, store]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ../tags/[tag, which]
import ./[sorting, table]

{.push raises: [].}

func rowColumns*(
    verbose: bool, userId: UserId, shown = Searched(), matching: seq[TagPattern] = @[]
): Sql =
  ## What a row of the listing is made of (see table.nim), each named, for `rowFields` to put in order; what is not
  ## recorded (or a place or name of '') is null. The path of the file (for `verbose`, or a column of `shown`) is
  ## where it was last seen, else its name; the tags are all of them for `verbose`, else those that match a pattern of
  ## `matching` for a column of `shown`.
  sqlOf(
    # which it is, and whether the user has it in their selection
    "a.id as id, " & whichSql() & ", a.id in "
  ) & selectedSql(userId) & (
    " as chosen, " & (
      if verbose or shown.paths:
      "coalesce((select min(path) from seen_file where file_id = f.id), f.name) as path, "
      else: "f.name as path, "
    ) & (
      # whether it has a start (said "no GPS" if not): -v only
      if verbose: "ST_Y(a.start_point) as slat, ST_X(a.start_point) as slon, "
      else: "null as slat, null as slon, "
    )
  ) & (
    # its tags, in order: -v; those --tags matched, for its column
    if verbose:
      sqlOf(
        "coalesce((select group_concat(tag, ' ') from (select tag from tagged " &
          "where activity_id = a.id order by tag)), '') as tags"
      )
    elif shown.tags:
      matchingSql(matching) & " as tags"
    else:
      sqlOf("'' as tags")
  )

const rowFields* =
  "id, start_epoch, end_epoch, sport, chosen, path, pname, aname, slat, slon, tags"
  ## the columns of a row, in the order `readRows` reads them

proc figureOf*(
    st: Store, a: Asked, id: ActivityId
): Option[float] {.raises: [StoreError].} =
  ## The figure of one activity for a value (none: it has none; of a value of one item, its best: `figureSql`).
  st.db.scalar(
    Option[float],
    sqlOf("select (") & figureSql(a, "figure") &
      sqlOf(
        ") from activity_all a join file f on f.id = a.file_id where a.id = :figureOf"
      )
      .with("figureOf", int64(id)),
  )

proc figures(
    st: Store, a: Asked, query: Sql
): Table[int64, seq[float]] {.raises: [StoreError].} =
  ## The figures of a column for the activities a query of rows gives (those that have any: `values.cellSql`).
  let among =
    sqlOf(
      " from activity_all a join file f on f.id = a.file_id where a.id in (select id from ("
    ) & query & "))"
  if a.value.item.isNone:
    for (id, x) in st.db.query(
      tuple[id: int64, x: Option[float]],
      sqlOf("select a.id, (") & cellSql(a, "cell") & ")" & among,
    ):
      if x.isSome:
        result[id] = @[x.get]
  else:
    for (id, x) in st.db.query(
      tuple[id: int64, x: Option[string]],
      sqlOf("select a.id, ") & cellSql(a, "cell") & among,
    ):
      if x.isSome:
        result[id] = figures(x)

proc readRows*(
    st: Store, query: Sql, columns: seq[Asked]
): seq[ListRow] {.raises: [StoreError].} =
  ## The rows a query gives (the columns `rowFields`), as listed, with the figures of `columns`.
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
    var figures: seq[seq[float]]
    for f in byValue:
      figures.add f.getOrDefault(r.id)
    result.add ListRow(
      id: ActivityId(r.id),
      which: infoOf(r),
      figures: figures,
      selected: r.chosen,
      path: r.path,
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

func orderedRows*(
    verbose: bool,
    userId: UserId,
    where: Sql,
    orderBy: Sql,
    shown = Searched(),
    matching: seq[TagPattern] = @[],
): Sql =
  ## The query of the rows (`rowFields`) of the activities `where` says (of `a`, `f`), in the order `orderBy` (what
  ## follows `order by`: `activityOrderSql`, or `selectionPlaceSql`), the first first; `shown` and `matching` as
  ## `rowColumns`.
  sqlOf("select " & rowFields & " from (select ") &
    rowColumns(verbose, userId, shown, matching) & ", row_number() over (order by " &
    orderBy & ") as place from activity_all a join file f on f.id = a.file_id where " &
    where & ") order by place"

proc selectionRows*(
    st: Session, verbose: bool, order: Option[Sorting], columns: seq[Asked]
): seq[ListRow] {.raises: [StoreError].} =
  ## The activities in the user's selection, in the order (none: the selection's own), its first first, with the figures
  ## of `columns`.
  let orderBy =
    if order.isSome:
      activityOrderSql(order.get)
    else:
      selectionPlaceSql(st.userId)
  readRows(
    st,
    orderedRows(verbose, st.userId, "a.id in " & selectedSql(st.userId), orderBy),
    columns,
  )
