## The impulse of the selected activities (ff/selectedimpulse.nim), which the plot's frame and the calendar's shade
## show: worked out by the first selected model, once the task `impulses` has worked them out.

import std/[algorithm, options, sequtils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/ff/[kept, selectedimpulse]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, rideworld, shims]

suite "ff: the impulse of the selected activities":
  teardown:
    useTestCache()
  test "by the first selected model, in time order; none before they are worked out":
    let w = world("selected-impulses")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check selectedImpulses(s).lumps.len == 0 # (the task has not run)
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    let got = selectedImpulses(s)
    check got.model.isSome and got.model.get.name == "default" and got.warnings.len == 0
    check got.lumps.len > 0 and got.lumps.allIt(it.value > 0)
    check got.lumps.mapIt(it.t) == got.lumps.mapIt(it.t).sorted
  test "only the selected activities; no model selected, a warning and nothing":
    let w = world("selected-impulses-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    s.db.execute("delete from activity_selection")
    check selectedImpulses(s).lumps.len == 0
    s.db.execute("delete from model_selection")
    let got = selectedImpulses(s)
    check got.model.isNone and got.lumps.len == 0
    check got.warnings.mapIt(it.plainText) ==
      @["no model is selected, so there is no impulse to show (see `nch ff --select`)"]
