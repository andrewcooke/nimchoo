## The bests as a subject (`subject/subjects`): the targets that the user's rides reached, for the summary to show one
## by one, each with the rides ranked by their best time over it (`ridesection.nim`).  They are fixed (`targets`), so
## there is no command to manage them; those selected are those that the selected activities reached, as the tags are.
## They are sorted by how many rides reached them.

import std/[options, sequtils]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/ui/[units, vocabulary]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ./targets

{.push raises: [].}

const bestsName* = "bests" ## the subject's name

func thingId*(t: Target): int64 =
  ## The number of the target as a thing of the subject.
  int64(ord(t))

type Reached = tuple[target: Target, best: float, rides: int]
  ## a target, its best time and how many rides have one

proc ofUser(st: Session): Sql =
  ## What follows `select`, for the bests of the user's activities.
  sqlOf(
    " from best b join activity a on a.id = b.activity_id join file f on f.id = a.file_id where f.user_id = :bestsUser"
  )
    .with("bestsUser", st.userId)

proc reached(st: Session, which: Sql): seq[Reached] {.raises: [StoreError].} =
  ## The targets that the user's activities reached and that are `which` (SQL, of the target `b.target`), in order.
  st.db.query(
    Reached,
    sqlOf("select b.target, min(b.elapsed_s), count(*)") & ofUser(st) & " and " & which &
      " group by b.target order by b.target",
  )

proc targetsOf(st: Session, which: Sql): seq[Pick] {.raises: [StoreError].} =
  ## Those of `reached`, each said: "10km (12m51s@46.7kmh, 1,047 rides)".
  for (target, best, rides) in reached(st, which):
    let label =
      target.shown & plain(" (") & target.timeShown(best) &
      plain(", " & counted(rides, "ride", "rides") & ")")
    result.add Pick(
      id: target.thingId,
      start: none(int64),
      short: target.shown.text,
      label: label.text,
    )

proc selectedTargets(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The targets that the selected activities reached.
  targetsOf(
    st,
    sqlOf("b.target in (select target from best where activity_id in ") &
      selectedSql(st.userId) & ")",
  )

proc allTargets(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The targets that any of the user's activities reached.
  targetsOf(st, sqlOf("1"))

proc table(st: Session): Listed {.nimcall, raises: [StoreError].} =
  ## The targets of `allTargets`, each with its best time and how many rides have one.  The time does not sort them:
  ## over another target it is no better or worse.
  let selected = selectedTargets(st).mapIt(it.id)
  result.grid = grid(@["target", "time", "rides"])
  result.sortedBy = @[("target", "target"), ("rides", "rides")]
  for r in reached(st, sqlOf("1")):
    let id = r.target.thingId
    result.grid.rows.add row(
      @[r.target.shown, r.target.timeShown(r.best), plain(count(r.rides))],
      selectedIf(id in selected),
      id = some(id),
    )

func keys(all: seq[Value]): seq[SortKey] =
  @[
    SortKey(
      name: "target",
      help: ~"the distances, then the climbs, the smaller first",
      prefixed: false,
      sql: sqlOf("b.target"),
    ),
    SortKey(
      name: "rides",
      help: ~"the most rides first",
      descending: true,
      prefixed: false,
      sql: sqlOf("count(*)"),
    ),
  ]

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  ## The targets `ids` in the order.
  st.db.query(
    int64,
    (
      sqlOf("select b.target") & ofUser(st) &
      " and b.target in (select value from json_each(:ids))"
    ).with("ids", jsonList(ids)) & " group by b.target order by " &
      orderSql(order, @[("b.target", false)]),
  )

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  selectedTargets(st).mapIt(it.id)

const bestsSubject = Subject(
  name: bestsName,
  summary: ~"the distances and the categories of climb that the activities of the selection have a best time over",
  selected: selected,
  via: some("activity"),
  emptyHint: ~"see `nch activities --select`",
  pick: some(
    Picking(
      selection: selectedTargets,
      all: allTargets,
      table: table,
      sorts: Sorts(keys: keys, rank: rank),
    )
  ),
)

proc contribution*(): Contribution =
  ## The bests, offered to the subjects.
  contribute(subjectPoint, bestsSubject)
