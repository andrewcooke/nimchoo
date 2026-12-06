## Changing a segment: its name (given by a person, or found by the program) and whether it is retired.  Every change of
## a name gives the segment its number among those that share it again (`ordinal.nim`).

import std/strutils
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./ordinal

{.push raises: [].}

proc rename*(st: Store, id: int64, name: string) {.raises: [StoreError].} =
  ## Give the segment a name of the person's choosing: kept, and not looked at again by the program.
  st.db.execute(
    "update segment set name = :name, manual = 1 where id = :id",
    name = name.strip,
    id = id,
  )
  assignNumber(st, id)

proc setAuto*(st: Store, id: int64) {.raises: [StoreError].} =
  ## Forget the name (null): the command then names the segment again (a climb: `climbs/naming`) from the places near it (`ensureSegmentNames`).
  st.db.execute("update segment set name = null, manual = 0 where id = :id", id = id)
  assignNumber(st, id)

proc setRetired*(st: Store, id: int64, retired: bool) {.raises: [StoreError].} =
  ## Hide the segment from the lists, or show it again.  Nothing else changes: it keeps its efforts, its place in the
  ## numbering of its name, and takes the efforts of new rides.
  st.db.execute(
    "update segment set retired = :retired where id = :id", retired = retired, id = id
  )

proc setFoundName*(st: Store, id: int64, name: string) {.raises: [StoreError].} =
  ## The name the program found for the segment ("" when nothing was near it: looked at, and nothing to call it).
  st.db.execute("update segment set name = :name where id = :id", name = name, id = id)
  assignNumber(st, id)
