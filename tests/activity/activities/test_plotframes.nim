## The impulse of the selected activities (`plotframes.selectedImpulses`), which the plot's frame and the calendar's shade
## show: worked out by the first selected model, once its `prepare` has worked them out.

import std/[algorithm, options, sequtils, unittest]
import nimchoo/core/line
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/activities/plotframes
import nimchoo/pkg/activity/ff/impulses
from nimchoo/registry import allAccess, allFragments
import ../../support/[env, rideworld]

suite "activities: the impulse of the selected activities":
  teardown:
    useTestCache()
  test "by the first selected model, in time order; none before they are worked out":
    let w = world("selected-impulses")
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
    check selectedImpulses(s).lumps.len == 0 # (the prepare has not run)
    discard ensureFirst(s)
    let got = selectedImpulses(s)
    check got.model.isSome and got.model.get.name == "default" and got.warnings.len == 0
    check got.lumps.len > 0 and got.lumps.allIt(it.value > 0)
    check got.lumps.mapIt(it.t) == got.lumps.mapIt(it.t).sorted
  test "only the selected activities; no model selected, a warning and nothing":
    let w = world("selected-impulses-none")
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
    discard ensureFirst(s)
    s.db.execute("delete from activity_selection")
    check selectedImpulses(s).lumps.len == 0
    s.db.execute("delete from model_selection")
    let got = selectedImpulses(s)
    check got.model.isNone and got.lumps.len == 0
    check got.warnings.mapIt(it.plainText) ==
      @["no model is selected, so there is no impulse to show (see `nch ff --select`)"]
