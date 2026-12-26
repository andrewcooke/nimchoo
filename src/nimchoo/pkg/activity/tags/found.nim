## The tags a scope of `nch tags` means (`params.nim`), counted, added, removed and renamed: each one statement in SQL
## over the tags of the user's activities.

import std/[options, strformat]
import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/starts
import ../../spine/selection/selection
import ../../spine/user/session
import ./[params, tag]

{.push raises: [].}

func patternsSql(patterns: seq[TagPattern]): Sql =
  ## " and (t.tag glob :p0 or ...)": the tag matches any of the patterns (nothing, if there are none).
  if patterns.len == 0:
    return
  var parts: seq[Sql]
  for k, p in patterns:
    parts.add matchSql(p, fmt"namePattern{k}")
  result = sqlOf(" and (") & parts[0]
  for p in parts[1 .. ^1]:
    result = result & " or " & p
  result = result & ")"

proc rowsSql(st: Session, scope: TagScope): Sql =
  ## " from ... where ...": the tags (`t`) of the user's activities (`a`) that the scope means.
  result = sqlOf(
      " from tagged t join activity a on a.id = t.activity_id join file f on f.id = a.file_id where f.user_id = :owner"
    )
    .with("owner", st.userId)
  let selected = sqlOf(" and t.activity_id in ") & selectedSql(st.userId)
  case scope.kind
  of tsSelection:
    result = result & selected
  of tsAll:
    discard
  of tsMatching:
    if scope.within:
      result = result & selected
    result = result & patternsSql(scope.patterns) & startsSql(scope.starts, scope.clock)

proc counts*(
    st: Session, scope: TagScope
): seq[tuple[tag: string, n: int]] {.raises: [StoreError].} =
  ## Each tag the scope means, and how many activities have it, in order.
  st.db.query(
    tuple[tag: string, n: int],
    sqlOf("select t.tag, count(*)") & st.rowsSql(scope) &
      " group by t.tag order by t.tag",
  )

proc activitiesSql(st: Session, scope: TagScope): Sql =
  ## The activities the scope means: the selected ones, all of the user's, or those that have a tag it finds (with
  ## `--starts` alone, that started then).
  case scope.kind
  of tsSelection:
    sqlOf("select * from ") & selectedSql(st.userId)
  of tsAll:
    sqlOf(
      "select a.id from activity a join file f on f.id = a.file_id where f.user_id = :owner"
    )
      .with("owner", st.userId)
  of tsMatching:
    if scope.patterns.len > 0:
      sqlOf("select distinct t.activity_id") & st.rowsSql(scope)
    else: # (those with no tag too)
      let started =
        sqlOf(
          "select a.id from activity a join file f on f.id = a.file_id where f.user_id = :owner"
        )
        .with("owner", st.userId) & startsSql(scope.starts, scope.clock)
      if scope.within:
        started & " and a.id in " & selectedSql(st.userId)
      else:
        started

proc activityCount*(st: Session, scope: TagScope): int {.raises: [StoreError].} =
  ## How many activities the scope means.
  st.db.scalar(int, sqlOf("select count(*) from (") & st.activitiesSql(scope) & ")")

type Tagged* = tuple[id: ActivityId, tag: string] ## a tag that an activity has

proc taggedIn*(st: Session, scope: TagScope): seq[Tagged] {.raises: [StoreError].} =
  ## The tags the scope means, each with an activity that has it.
  st.db.query(Tagged, sqlOf("select t.activity_id, t.tag") & st.rowsSql(scope))

proc without*(
    st: Session, scope: TagScope, tag: Tag
): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities the scope means that do not have the tag.
  st.db.query(
    ActivityId,
    st.activitiesSql(scope) &
      sqlOf(" except select activity_id from tagged where tag = :without").with(
        "without", $tag
      ),
  )

proc addTo*(
    st: Session, scope: TagScope, tags: seq[Tag]
): tuple[activities, added: int] {.raises: [StoreError].} =
  ## Give the activities of the scope these tags (one that has a tag already keeps it): how many activities, and how
  ## many tags were new, all in one transaction.  With no activity nothing is written: a tag is one that an activity
  ## has.
  let ids = st.db.query(int64, st.activitiesSql(scope))
  result.activities = ids.len
  if ids.len == 0:
    return
  var added = 0
  st.writing:
    for t in tags:
      st.db.keepTag(t)
      st.db.execute(
        "insert or ignore into activity_tag(activity_id, tag_id) select value, (select id from tag where name = :tag) from json_each(:ids)",
        tag = $t,
        ids = jsonList(ids),
      )
      added += st.db.scalar(int, "select changes()")
  result.added = added

proc remove*(st: Session, scope: TagScope): int {.raises: [StoreError].} =
  ## Remove the tags the scope means from their activities; how many were removed.
  st.writing:
    st.db.execute(
      sqlOf(
        "delete from activity_tag where (activity_id, tag_id) in (select t.activity_id, t.tag_id"
      ) & st.rowsSql(scope) & ")"
    )
  st.db.scalar(int, "select changes()")

proc merges*(st: Session, scope: TagScope, new: Tag): int {.raises: [StoreError].} =
  ## How many of the activities with the tag the scope finds have `new` already (renaming would make the two one).
  st.db.scalar(
    int,
    sqlOf("select count(*)") & st.rowsSql(scope) &
      sqlOf(
        " and exists (select 1 from tagged n where n.activity_id = t.activity_id and n.tag = :new)"
      )
      .with("new", $new),
  )

proc rename*(st: Session, scope: TagScope, new: Tag): int {.raises: [StoreError].} =
  ## Give the tags the scope finds (one tag) the name `new`; where an activity has `new` already the old one goes.  How
  ## many activities have `new` now from them.
  let ids = st.db.query(int64, sqlOf("select t.activity_id") & st.rowsSql(scope))
  let old = st.db.query(int64, sqlOf("select distinct t.tag_id") & st.rowsSql(scope))
  st.writing:
    st.db.keepTag(new)
    let newId = st.db.scalar(int64, "select id from tag where name = :new", new = $new)
    for o in old:
      if o != newId: # (otherwise the same tag: nothing to do)
        st.db.execute(
          """delete from activity_tag where tag_id = :old and activity_id in (select value from json_each(:ids))
           and activity_id in (select activity_id from activity_tag where tag_id = :new)""",
          old = o,
          ids = jsonList(ids),
          new = newId,
        )
        st.db.execute(
          """update activity_tag set tag_id = :new
           where tag_id = :old and activity_id in (select value from json_each(:ids))""",
          new = newId,
          old = o,
          ids = jsonList(ids),
        )
  ids.len
