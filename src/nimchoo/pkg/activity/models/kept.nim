## What `models` keeps up to date (the point `upkeep/tasks`): `impulses`, the lumps that the user's activities lack
## for the user's impulses.  An import runs it, so that they are ready for the first view; a view whose shades or
## sections read them (`impulse_lump`, among their `tables`) runs it first.  A user with no FTHR is told that the
## impulses wait for one, and nothing is done: it is not a failure (an import by a user who has not set one goes on).

import std/options
import ../../../core/[errors, line, markup]
import ../../spine/user/[profile, session]
import ../../registry/upkeep/[step, upkeep]
import ./[calc, impulses, models]

{.push raises: [].}

proc workOutImpulses(
    st: Session, ctx: StepContext
): seq[StepReport] {.raises: [StoreError, DownloadError].} =
  ## What the user's activities lack for the impulses; what to say of the faults of the sensor in their heart rates.
  if load(st.db, st.userId, Impulse).len == 0:
    return
  if fthrOf(st.db, st.userId).isNone:
    return @[
      StepReport(
        kind: rkWarning,
        line: ~"the impulses wait for an FTHR, which {st.userName} has not set (`nch users --edit {st.userName} --fthr BPM`)",
      )
    ]
  for l in ensureImpulses(st):
    result.add StepReport(kind: rkAdvisory, line: l)

const impulsesTask* = Upkeep(
  name: "impulses",
  keeps: @["impulse_lump"],
  run: workOutImpulses,
  failed: "the impulses could not be worked out",
) ## what the user's activities lack for the impulses
