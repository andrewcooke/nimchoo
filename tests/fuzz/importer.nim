## libFuzzer target: the importer's reader of FIT files (`readActivities`), with and without the heart-rate channel.

import nimchoo/core/errors
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/spine/importer/extract
import nimchoo/pkg/library/warnings/warnings
import ./harness
import ../support/choochoo

let profile = loadProfile(sdkProfile)

proc LLVMFuzzerTestOneInput(
    data: ptr UncheckedArray[byte], len: csize_t
): cint {.exportc, cdecl.} =
  let bytes = asBytes(data, len)
  for channels in [@[], @["heart_rate"]]:
    var ws: seq[Warning]
    try:
      discard readActivities(profile, bytes, ws, channels)
    except FitError, ImportError:
      discard
  0
