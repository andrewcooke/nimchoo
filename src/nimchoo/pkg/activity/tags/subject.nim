## The tags as a subject (`subject/subjects`): the tags of the selected activities, as `nch tags` shows them, or with
## `--all` those of all the user's activities, in order, for the summary to show one by one (the
## activities package gives a tag's page its rides).  A tag has no keys to sort by.

import std/[options, sequtils]
import ../../../core/[errors, extension, line, markup, tabular]
import ../../library/ui/vocabulary
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]
import ./listing

{.push raises: [].}

proc tagsOf(st: Session, activities: Sql): seq[Pick] {.raises: [StoreError].} =
  ## The tags of the activities `activities` (what follows `in`), each once, in order.
  for (id, name) in st.db.query(
    (int64, string),
    sqlOf("select distinct t.tag_id, t.tag from tagged t where t.activity_id in ") &
      activities & " order by t.tag",
  ):
    result.add Pick(id: id, start: none(int64), short: name, label: name)

proc selectedTags(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The tags of the selected activities.
  tagsOf(st, selectedSql(st.userId))

proc ofUser(st: Session): Sql =
  ## What follows `select`, for the tags of the user's activities, a row for each activity that has one.
  sqlOf(
    " from tagged t join activity a on a.id = t.activity_id join file f on f.id = a.file_id where f.user_id = :tagsUser"
  )
    .with("tagsUser", st.userId)

proc allTags(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The tags of the user's activities.
  tagsOf(
    st,
    sqlOf(
      "(select a.id from activity a join file f on f.id = a.file_id where f.user_id = :tagsUser)"
    )
      .with("tagsUser", st.userId),
  )

proc table(st: Session): Listed {.nimcall, raises: [StoreError].} =
  ## The tags of the user's activities, each with how many have it, as `nch tags --all` lists them.
  let selected = selectedTags(st).mapIt(it.id)
  result.grid = grid(tagListHeadings)
  result.sortedBy = @[("tag", "name"), ("activities", "activities")]
  for (id, tag, n) in st.db.query(
    tuple[id: int64, tag: string, n: int],
    sqlOf("select t.tag_id, t.tag, count(*)") & ofUser(st) &
      " group by t.tag_id order by t.tag",
  ):
    result.grid.rows.add row(
      tagCells(tag, n), selectedIf(id in selected), id = some(id)
    )

func keys(all: seq[Value]): seq[SortKey] =
  @[
    SortKey(name: "name", help: ~"alphabetically", prefixed: false, sql: sqlOf("t.tag")),
    SortKey(
      name: "activities",
      help: ~"the most activities first",
      descending: true,
      prefixed: false,
      sql: sqlOf("count(*)"),
    ),
  ]

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  ## The tags `ids` in the order.
  st.db.query(
    int64,
    (
      sqlOf("select t.tag_id") & ofUser(st) &
      " and t.tag_id in (select value from json_each(:ids))"
    ).with("ids", jsonList(ids)) & " group by t.tag_id order by " &
      orderSql(order, @[("t.tag", false)]),
  )

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  selectedTags(st).mapIt(it.id)

const tagsSubject = Subject(
  name: "tags",
  summary: ~"the tags of the activities of the selection (see `nch tags`)",
  selected: selected,
  via: some("activity"),
  emptyHint: ~"see `nch activities --select`",
  pick: some(
    Picking(
      selection: selectedTags,
      all: allTags,
      table: table,
      sorts: Sorts(keys: keys, rank: rank),
    )
  ),
)

proc contribution*(): Contribution =
  ## The tags, offered to the subjects.
  contribute(subjectPoint, tagsSubject)
