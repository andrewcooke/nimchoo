## Completing the tags of `nch activities --tags`: those the user's activities have, that start with what has been typed
## (case and accents aside).  (A pattern with `*` is the user's to write: only whole tags are offered.)  And their
## prefixes, for `--sort tag:PREFIX`.

import std/[sequtils, strutils]
import ../../../core/[errors, globals]
import ../../resource/db/[prefix, sqltext, statement]
import ../../spine/user/session

{.push raises: [].}

proc completeTags*(g: Globals, typed: string): seq[string] {.raises: [StoreError].} =
  ## The tags of the user's activities that start with `typed`, in order.
  let st = openSession(g)
  defer:
    st.close()
  st.db.query(
    string,
    sqlFrom(
      "select distinct t.tag from tagged t join activity a on a.id = t.activity_id " &
        "join file f on f.id = a.file_id where f.user_id = :user and ",
      "activities",
    )
      .with("user", st.userId) & foldedPrefix("t.tag", typed) & " order by t.tag",
  )

proc completeTagPrefixes*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The first parts of the user's tags that have more than one ("bike" of `bike:cotic`), that start with `typed`.
  completeTags(g, typed).filterIt(':' in it).mapIt(it[0 ..< it.find(':')]).deduplicate
