## The names of the sectors as they are shown, "name₃" where a name is shared (the number is kept: `ordinal.nim`), read
## from the database; how a name is shown is `display.nim` (pure).

import std/tables
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./display

{.push raises: [].}

proc shownNames*(st: Store): Table[int64, string] {.raises: [StoreError].} =
  ## The name of every sector as it is shown.
  let sectors =
    st.db.query(Shown, "select id, name, coalesce(name_n, 0) from sector order by id")
  let texts = displayNames(sectors)
  for i, c in sectors:
    result[c.id] = texts[i]
