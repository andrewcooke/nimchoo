## Changing a segment: its name (given by a person, or found by the program) and whether it is retired.  Every change of
## a name gives the segment its number among those that share it again (`ordinal.nim`).

import std/strutils
import ../../../core/errors
import ../../resource/db/[sqltext, statement, store]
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

proc setFoundName*(st: Store, id: int64, name: string) {.raises: [StoreError].} =
  ## The name the program found for the segment ("" when nothing was near it: looked at, and nothing to call it).  A
  ## name found again the same as the one a change forgot (`forgetFoundNames`) keeps its number.
  st.db.execute("update segment set name = :name where id = :id", name = name, id = id)
  let same = st.db.scalar(
    int,
    "select coalesce(fold(trim(name_was)) = fold(trim(name)), 0) from segment where id = :id",
    id = id,
  )
  if same == 0:
    assignNumber(st, id)
  st.db.execute("update segment set name_was = null where id = :id", id = id)

proc forgetFoundNames*(st: Store, ids: seq[int64]) {.raises: [StoreError].} =
  ## Forget the names the program found for these segments (null: not named yet), so that they are named again; a name
  ## given by a person stays.  The name is kept aside (`name_was`) for its number.
  st.db.execute(
    """update segment set name_was = name, name = null
      where manual = 0 and name is not null and id in (select value from json_each(:ids))""",
    ids = jsonList(ids),
  )

proc setRetired*(st: Store, id: int64, retired: bool) {.raises: [StoreError].} =
  ## Hide the segment from the lists, or show it again.  It keeps its efforts, its place in the numbering of its name,
  ## and takes the efforts of new rides (a package that keeps segments of its own may forget them when one is retired).
  st.db.execute(
    "update segment set retired = :retired where id = :id", retired = retired, id = id
  )
