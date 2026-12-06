## The activities of a FIT file: its recording (`fit/activity.nim`), made into activities by the rules every format shares
## (`ride/finish.nim`).

import ../../../core/errors
import ../../library/ride/[activity, finish]
import ../../library/warnings/warnings
import ../../format/fit/[activity, model]

{.push raises: [].}

proc readActivities*(
    p: Profile, data: sink seq[byte], ws: var seq[Warning]
): seq[ActivityData] {.raises: [FitError, ImportError].} =
  ## The activities in a FIT file, in order of start time (`session` is the position of the session message in the
  ## file).  Warnings (the reader's and ours) are added to `ws`.  Raises FitError if the file cannot be read, ImportError
  ## if it holds no usable activity.
  finish(readRecording(p, data, ws), ws)
