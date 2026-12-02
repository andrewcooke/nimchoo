## Profiling is on only when the run starts with NCH_PROFILE (it is read once), so a test run sees it off: then nothing
## is kept and it costs nothing.  (With it on, `nch import` prints the report: dev/HISTORY.md has examples.)

import std/[os, unittest]
import nimchoo/packages/util/profiling/profiling

suite "profiling: off unless asked":
  test "the work is done, and nothing is kept or reported":
    if existsEnv("NCH_PROFILE"):
      skip() # (a run that profiles itself)
    else:
      var done = false
      timed "a phase":
        done = true
      check done and not enabled
      check takePhases().len == 0 and report() == ""
