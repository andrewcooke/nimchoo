## The tags as a subject (`subject/subjects`): the tags of the selected activities, as `nch tags` shows them, or with
## `--all` those of all the user's activities, in order, for the summary to show one by one (the
## activities package gives a tag's page its rides).  A tag has no keys to sort by.

import std/[options, sequtils]
import ../../../core/[errors, extension, markup]
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/[sort, subjects, values]

{.push raises: [].}

proc tagsOf(st: Session, activities: Sql): seq[Pick] {.raises: [StoreError].} =
  ## The tags of the activities `activities` (what follows `in`), each once, in order.
  for (id, name) in st.db.query(
    (int64, string),
    sqlOf("select distinct t.tag_id, t.tag from tagged t where t.activity_id in ") &
      activities & " order by t.tag",
  ):
    result.add Pick(id: id, start: none(int64), label: name)

proc selectedTags(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The tags of the selected activities.
  doAssert order.isNone, "a tag has no keys to sort by"
  tagsOf(st, selectedSql(st.userId))

proc allTags(
    st: Session, order: Option[Sorting]
): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The tags of the user's activities.
  doAssert order.isNone, "a tag has no keys to sort by"
  tagsOf(
    st,
    sqlOf(
      "(select a.id from activity a join file f on f.id = a.file_id where f.user_id = :tagsUser)"
    )
      .with("tagsUser", st.userId),
  )

proc rank(
    st: Session, ids: seq[int64], order: Sorting
): seq[int64] {.nimcall, raises: [StoreError].} =
  raiseAssert "a tag has no keys to sort by"

func keys(all: seq[Value]): seq[SortKey] =
  @[]

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  selectedTags(st, none(Sorting)).mapIt(it.id)

const tagsSubject = Subject(
  name: "tags",
  summary: ~"the tags of the activities of the selection (see `nch tags`)",
  selected: selected,
  emptyHint: ~"see `nch activities --select`",
  pick: some(Picking(selection: selectedTags, all: allTags, keys: keys, rank: rank)),
)

proc contribution*(): Contribution =
  ## The tags, offered to the subjects.
  contribute(subjectPoint, tagsSubject)
