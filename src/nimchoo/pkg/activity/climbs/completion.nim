## Completing climbs by name (`sectors/byname`, for the climbs): `nch climbs --edit NAME` takes a whole name, as `--all`
## shows it, and `nch activities --climbs TEXT...` a word at a time.

import ../../../core/[errors, globals]
import ../sectors/byname
import ./sectorkind

{.push raises: [].}

proc completeClimbNames*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The names of the climbs (as shown) that start with `typed`, in order.
  completeNames(g, climbKind, typed)

proc completeClimbWords*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The words of the names of climbs that start with `typed`, in order.
  completeWords(g, climbKind, typed)
