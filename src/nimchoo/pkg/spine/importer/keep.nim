## How a line of the script of settings (`db/given`) says which activities it is about: by when they started, to the
## second, in UTC.

import std/[options, sequtils, times]
import ../../../core/[errors, globals]
import ../../library/ui/clockspans
import ../../resource/db/[given, sqltext, statement]
import ../user/session
import ./starts

{.push raises: [].}

func instantText(start: int64): string =
  {.cast(noSideEffect).}:
    try:
      start.fromUnix.utc.format("yyyy-MM-dd'T'HH:mm:ss'Z'")
    except ValueError:
      raiseAssert "a fixed format"

func ofUser*(st: Session, words: Setting): Setting =
  ## A command about the user's own.
  @["--user", st.userName] & words

proc startsOf*(
    st: Session, ids: seq[ActivityId]
): seq[string] {.raises: [StoreError].} =
  ## When each of the activities started, as `--starts` takes it.
  st.db
    .query(
      int64,
      "select start_epoch from activity_all where id in (select value from json_each(:ids)) order by start_epoch, id",
      ids = jsonList(ids),
    )
    .mapIt(instantText(it))

proc twinsOf*(
    st: Session, ids: seq[ActivityId]
): seq[tuple[id: ActivityId, path: string]] {.raises: [StoreError].} =
  ## Those of the activities that another of the user's started at the same second as (the same ride imported twice), each
  ## with a path its file was imported from, which tells the two apart.
  st.db.query(
    tuple[id: ActivityId, path: string],
    """select a.id, coalesce((select min(s.path) from seen_file s where s.file_id = f.id), f.name)
      from activity_all a join file f on f.id = a.file_id
      where a.id in (select value from json_each(:ids)) and exists (
        select 1 from activity_all o join file g on g.id = o.file_id
          where o.start_epoch = a.start_epoch and o.id != a.id and g.user_id = f.user_id)
      order by a.id""",
    ids = jsonList(ids),
  )

proc tellMissing*(
    g: Globals, st: Session, spans: seq[ClockSpan], clock: Clock
) {.raises: [StoreError].} =
  ## Say (`notThere`) in how many of the spans the user has no activity, for the script of settings.
  if not g.repeating.isNil:
    g.notThere startless(st, spans, clock)
