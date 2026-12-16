## The climbs that criteria find (`nch climbs CRITERIA`, `--all`): the search of every kind of sector (`sectors/found`),
## with the criteria that are the climbs' own: their categories, and the near copies (`copies.nim`).

import std/json
import ../../../core/errors
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../registry/subject/[sort, subjects]
import ../sectors/found
import ./[climbvalues, copies, params, sectorkind]

{.push raises: [].}

proc own(st: Session, c: ClimbCriteria): seq[Sql] {.raises: [StoreError].} =
  ## The conditions of the criteria that are the climbs' own: the near copies, and the categories.
  if c.duplicates:
    result.add sqlOf("s.id in (select value from json_each(:duplicates))").with(
      "duplicates", jsonList(duplicateClimbs(st, c.retired))
    )
  if c.categories.len > 0:
    result.add sqlOf("c.category in (select value from json_each(:categories))").with(
      "categories", $(%c.categories)
    )

proc foundClimbs*(
    st: Session,
    c: ClimbCriteria,
    among = amEvery,
    also = false,
    order: Sorting = defaultClimbOrder,
): Found {.raises: [StoreError].} =
  ## The climbs that the criteria find, in the order (`sectors/found.foundOf`).
  foundOf(st, climbKind, c.sectorCriteria, order, own(st, c), among, also)
