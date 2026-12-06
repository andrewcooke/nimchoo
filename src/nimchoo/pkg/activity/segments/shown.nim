## The names of the segments as they are shown, "name₃" where a name is shared (the number is kept: `ordinal.nim`), read
## from the database; how a name is shown is `display.nim` (pure).

import std/tables
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./display

{.push raises: [].}

proc shownNames*(st: Store): Table[int64, string] {.raises: [StoreError].} =
  ## The name of every segment as it is shown.
  let segments =
    st.db.query(Shown, "select id, coalesce(name, ''), name_n from segment order by id")
  let texts = displayNames(segments)
  for i, c in segments:
    result[c.id] = texts[i]
