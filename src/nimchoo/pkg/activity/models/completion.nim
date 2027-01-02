## Completing the name of an impulse or a model (`nch models --edit NAME`): the user's whose names start with what has
## been typed.

import ../../../core/[errors, globals]
import ../../resource/db/[prefix, sqltext, statement]
import ../../spine/user/session

{.push raises: [].}

proc complete(g: Globals, table, typed: string): seq[string] {.raises: [StoreError].} =
  ## The names in the table that start with `typed`, in order.
  let st = openSession(g)
  defer:
    st.close()
  st.db.query(
    string,
    sqlOf("select name from " & table & " where user_id = :user and ").with(
      "user", st.userId
    ) & foldedPrefix("name", typed) & sqlOf(" order by folded"),
  )

proc completeImpulses*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The names of the user's impulses that start with `typed`, in order.
  complete(g, "impulse", typed)

proc completeModels*(g: Globals, typed: string): seq[string] {.raises: [StoreError].} =
  ## The names of the user's models that start with `typed`, in order.
  complete(g, "model", typed)
