## What `ff` keeps up to date (the point `upkeep/tasks`): `impulses`, those that the user's activities lack for the
## selected models.  An import runs it, so that the impulses are ready for the first view; a view whose frames, shades
## or sections read them asks for it first (their `needs`).  A user with no FTHR is told that the impulses wait for one,
## and nothing is done: it is not a failure (an import by a user who has not set one goes on).

import std/[options, strformat]
import ../../../core/[errors, line]
import ../../spine/user/[profile, session]
import ../../registry/upkeep/[step, upkeep]
import ./[impulses, models]

{.push raises: [].}

proc workOutImpulses(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## The impulses the user's activities lack for the selected models; what to say of the faults of the sensor in their heart rates.
  let ms = selectedModels(st.db, st.userId)
  if ms.len == 0:
    return
  if fthrOf(st.db, st.userId).isNone:
    return @[
      StepReport(
        kind: rkWarning,
        text:
          fmt"the impulses wait for an FTHR, which {st.userName} has not set (`nch users --edit {st.userName} --fthr BPM`)",
        style: styleName"warn",
      )
    ]
  for l in ensureImpulses(st, ms):
    result.add StepReport(kind: rkAdvisory, text: l.text, style: styleName"warn")

const impulsesTask* = Upkeep(
  name: "impulses", run: workOutImpulses, failed: "the impulses could not be worked out"
) ## the impulses the user's activities lack for the selected models
