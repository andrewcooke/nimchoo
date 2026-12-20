## What a tag and a pattern of tags are, how they are matched, and how they are kept: the one place tags are read from
## text and written to the database.  `Tag` and `TagPattern` can only hold what is allowed.

import std/[options, strformat, unicode]
import ../../../core/[errors, ids]
import ../../library/fold/fold
import ../../resource/db/[sqltext, statement, store]

{.push raises: [].}

type
  Tag* = distinct string
    ## letters, digits, `-`, `_` and `:`, not starting with `-`; folded (lower case, no accents: `fold`), as it is
    ## matched, kept and shown
  TagPattern* = distinct string ## as a tag (folded too), and `*` for anything

func `$`*(t: Tag): string {.borrow.}
func `==`*(a, b: Tag): bool {.borrow.}
func `$`*(p: TagPattern): string {.borrow.}
func `==`*(a, b: TagPattern): bool {.borrow.}

func problemOf(text: string, star: bool): Option[string] =
  ## What is wrong with `text` as a tag (or, with `star`, a pattern); none if nothing is.
  let what = if star: "a pattern of tags" else: "a tag"
  if text.len == 0:
    return some(fmt"{what} is not empty")
  if text[0] == '-':
    return
      some(fmt"{what} does not start with '-' (it would read as an option): '{text}'")
  for r in text.runes:
    let fine =
      r.isAlpha or (r.int32 >= ord('0') and r.int32 <= ord('9')) or
      r.int32 in [ord('-'), ord('_'), ord(':')] or (star and r.int32 == ord('*'))
    if not fine:
      let allowed =
        if star:
          "letters, digits, '-', '_', ':' and '*'"
        else:
          "letters, digits, '-', '_' and ':'"
      return some(fmt"{what} holds only {allowed}: '{text}' has '{r}'")
  none(string)

func parseTag*(text: string): tuple[tag: Option[Tag], problem: Option[string]] =
  ## `text` as a tag (folded: `Bike:Montaña` is `bike:montana`), or what is wrong with it.
  let p = problemOf(text, false)
  if p.isSome:
    (none(Tag), p)
  else:
    (some(Tag(foldText(text))), none(string))

func parsePattern*(
    text: string
): tuple[pattern: Option[TagPattern], problem: Option[string]] =
  ## `text` as a pattern of tags (`*` for anything), folded as a tag is, or what is wrong with it.
  let p = problemOf(text, true)
  if p.isSome:
    (none(TagPattern), p)
  else:
    (some(TagPattern(foldText(text))), none(string))

func matchSql*(p: TagPattern, name: string, tag = "t.tag"): Sql =
  ## SQL: that the tag `tag` (a column) matches the pattern (bound as `name`).  `*` is GLOB's: a tag holds none of GLOB's
  ## other marks.
  sqlOf(tag & " glob :" & name).with(name, $p)

func tagsSql*(patterns: openArray[TagPattern], activity = "a.id"): Sql =
  ## Conditions, each " and exists (...)", that the activity `activity` (a column of the query) has a tag matching every
  ## pattern (`matchSql`).
  for k, p in patterns:
    result =
      result &
      sqlOf(
        " and exists (select 1 from tagged t where t.activity_id = " & activity & " and "
      ) & matchSql(p, fmt"tagPattern{k}") & ")"

func matchingSql*(patterns: openArray[TagPattern], activity = "a.id"): Sql =
  ## SQL for the activity's tags that match any of the patterns (as `tagsSql` matches them), in order, between spaces;
  ## '' if none does.
  doAssert patterns.len > 0, "a tag matches some pattern"
  var any = sqlOf("(")
  for k, p in patterns:
    if k > 0:
      any = any & " or "
    any = any & matchSql(p, fmt"tagShown{k}")
  sqlOf(
    "coalesce((select group_concat(tag, ' ') from (select t.tag from tagged t where t.activity_id = " &
      activity & " and "
  ) & any & ") order by t.tag)), '')"

proc keepTag*(db: DbConn, t: Tag) {.raises: [StoreError].} =
  ## Make the tag, if there is none of its name, so that an activity can be given it (`tag.id`).
  db.execute("insert or ignore into tag(name) values (:tag)", tag = $t)

proc addTags*(
    db: DbConn, activity: ActivityId, tags: openArray[Tag]
): int {.raises: [StoreError].} =
  ## Give the activity these tags (one it has already stays); how many were new.  On a connection, so that an import step
  ## writes inside the importer's transaction.
  for t in tags:
    db.keepTag(t)
    db.execute(
      "insert or ignore into activity_tag(activity_id, tag_id) select :activity, id from tag where name = :tag",
      activity = activity,
      tag = $t,
    )
    result += db.scalar(int, "select changes()")
