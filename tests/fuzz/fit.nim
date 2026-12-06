## libFuzzer target: the FIT reader as `nch fit` uses it, as text and as CSV.

import nimchoo/core/errors
import nimchoo/pkg/format/fit/command
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/library/warnings/warnings
import ./harness
import ../support/choochoo

let profile = loadProfile(sdkProfile)
  # (once: a test tool may have module-level state, and loading takes 30 ms)

proc LLVMFuzzerTestOneInput(
    data: ptr UncheckedArray[byte], len: csize_t
): cint {.exportc, cdecl.} =
  let bytes = asBytes(data, len)
  for csv in [false, true]:
    var lines: seq[string]
    var warnings: seq[Warning]
    try:
      renderInto(profile, bytes, csv, lines, warnings)
    except FitError:
      discard
  0
