## libFuzzer target: the reader of FIT files and what is made of a ride (`readActivities`: `fit/activity`,
## `ride/finish`).

import nimchoo/core/errors
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/format/fit/load
import ./harness
import ../support/[choochoo, rides]

let profile = loadProfile(sdkProfile)

proc LLVMFuzzerTestOneInput(
    data: ptr UncheckedArray[byte], len: csize_t
): cint {.exportc, cdecl.} =
  let bytes = asBytes(data, len)
  var ws: seq[Warning]
  try:
    discard readActivities(profile, bytes, ws)
  except FitError, ImportError:
    discard
  0
