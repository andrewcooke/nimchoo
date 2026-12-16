## Completing segments by name (`sectors/byname`, for the segments): `nch segments --edit NAME` takes a whole name, as
## `--all` shows it.

import ../../../core/[errors, globals]
import ../sectors/byname
import ./sectorkind

{.push raises: [].}

proc completeSegmentNames*(
    g: Globals, typed: string
): seq[string] {.raises: [StoreError].} =
  ## The names of the segments (as shown) that start with `typed`, in order.
  completeNames(g, segmentKind, typed)
