## Completing the tags of `nch activities --tags`: those the user's activities have, that start with what has been typed
## (case and accents aside).  (A pattern with `*` is the user's to write: only whole tags are offered.)  And the keys of
## `--sort`, with `tag:` and each prefix of those tags.

import std/[sequtils, strutils]
import ../../../core/[errors, extension, globals]
import ../../resource/db/[prefix, sqltext, statement]
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ./sorting

{.push raises: [].}

proc completeTags*(g: Globals, typed: string): seq[string] {.raises: [StoreError].} =
  ## The tags of the user's activities that start with `typed`, in the order of their folded forms.
  let st = openSession(g)
  defer:
    st.close()
  st.db.query(
    string,
    sqlFrom(
      "select tag from (select distinct t.tag, t.folded from activity_tag t join activity a on a.id = t.activity_id " &
        "join file f on f.id = a.file_id where f.user_id = :user and ",
      "activities",
    )
      .with("user", st.userId) & foldedPrefix("t.tag", typed) & ") order by folded, tag",
  )

proc completeSortKeys*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The keys of `--sort` that start with `typed`: `tag:` with each prefix the user's tags have (`tag:bike`).
  let plain = activityKeys(activityValues(g.extensions.get(valuePoint)))
    .filterIt(not it.prefixed)
    .mapIt(it.name)
  var prefixes: seq[string]
  for t in completeTags(g, ""):
    if ':' in t:
      let p = "tag:" & t[0 ..< t.find(':')]
      if p notin prefixes:
        prefixes.add p
  (plain & prefixes).filterIt(it.startsWith(typed))
