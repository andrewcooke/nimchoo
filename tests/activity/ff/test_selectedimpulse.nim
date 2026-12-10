## The impulse of the selected activities (ff/selectedimpulse.nim), which the plot's frame and the calendar's shade
## show: worked out by the first selected model, once the task `impulses` has worked them out.

import std/[algorithm, options, sequtils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/activity/ff/[impulses, kept, models, selectedimpulse]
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

suite "ff: a ride's impulse is the same wherever it is shown":
  teardown:
    useTestCache()
  test "a model with tags counts only the rides they match: in the listing's value, the plot and calendar, the summary":
    let w = world("impulse-everywhere")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    let ride = s.db.scalar(int64, "select id from activity")
    s.db.execute(
      "insert into activity_tag(activity_id, tag, folded) values (:id, 'x:yes', 'x:yes')",
      id = ride,
    )
    let value = extensions.get(valuePoint).filterIt(it.name == "impulse")[0]
    proc shown(): seq[float] =
      ## the ride's impulse in the listing, the plot's bars and the calendar's shade, the curves and the summary
      let m = selectedModels(s.db, s.userId)[0]
      @[
        s.db
          .scalar(
            Option[float],
            sqlOf("select ") & value.sql &
              sqlOf(" from activity a where a.id = :id").with("id", ride),
          )
          .get(0.0),
        selectedImpulses(s).lumps.mapIt(it.value).foldl(a + b, 0.0),
        userLumps(s.db, s.userId, m).mapIt(it.value).foldl(a + b, 0.0),
        rideImpulse(s.db, ride, m).get(0.0),
      ]

    let m = selectedModels(s.db, s.userId)[0]
    s.db.execute(
      "insert into ff_model_pattern(model_id, pattern, folded) values (:m, 'x:yes', 'x:yes')",
      m = m.id,
    )
    let counted = shown()
    check counted[0] > 0 and counted.allIt(abs(it - counted[0]) < 1e-9)
    s.db.execute(
      "update ff_model_pattern set pattern = 'x:no', folded = 'x:no' where model_id = :m",
      m = m.id,
    )
    check shown() == @[0.0, 0.0, 0.0, 0.0] # (the model does not count it: nowhere)
