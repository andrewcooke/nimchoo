## Reading a FIT file into activities in one call, as the import does (`fit/activity.readRecording`, then
## `ride/finish.finish`), for the tests of the reader and of what is made of a ride; and readers with a profile already in
## hand.

import std/options
import nimchoo/core/errors
import nimchoo/pkg/library/ride/[activity, finish]
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/format/fit/[activity, model]
import nimchoo/pkg/spine/importer/readers

proc readActivities*(
    p: Profile, data: seq[byte], ws: var seq[Warning]
): seq[ActivityData] {.raises: [FitError, ImportError].} =
  ## The activities of a FIT file, in order of start time; warnings added to `ws`.
  finish(readRecording(p, data, ws), ws)

proc readersOf*(p: Profile): Readers =
  ## Readers whose FIT profile is `p`.
  newReaders(
    some[ProfileSource](
      proc(): Profile {.closure, raises: [].} =
        p
    )
  )
