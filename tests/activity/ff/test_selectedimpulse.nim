## The impulse of the selected activities (ff/selectedimpulse.nim), which the calendar's shade
## shows: by the first selected impulse, once the task `impulses` has worked them out.

import std/[algorithm, options, sequtils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/[sqltext, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/activity/ff/[curve, impulses, kept, models, selectedimpulse]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, rideworld, shims]

suite "ff: the impulse of the selected activities":
  teardown:
    useTestCache()
  test "by the first selected impulse, in time order; none before they are worked out":
    let w = world("selected-impulses")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check selectedImpulses(s).lumps.len == 0 # (the task has not run)
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    let got = selectedImpulses(s)
    check got.by == "default" and got.warnings.len == 0
    check got.lumps.len > 0 and got.lumps.allIt(it.value > 0)
    check got.lumps.mapIt(it.t) == got.lumps.mapIt(it.t).sorted
  test "only the selected activities; no impulse selected, a warning and nothing":
    let w = world("selected-impulses-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    s.db.execute("delete from activity_selection")
    check selectedImpulses(s).lumps.len == 0
    s.db.execute("update impulse set selected = 0")
    let got = selectedImpulses(s)
    check got.lumps.len == 0
    check got.warnings.mapIt(it.plainText) ==
      @[
        "no impulse is selected, so there is none to show (see `nch impulses --select`)"
      ]

suite "ff: a ride's impulse is the same wherever it is shown":
  teardown:
    useTestCache()
  test "in the listing's value, the calendar and what a model adds up, if its tags count the ride":
    let w = world("impulse-everywhere")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    let ride = s.db.scalar(int64, "select id from activity")
    s.db.addTag(ride, "x:yes")
    let value = extensions.get(valuePoint).filterIt(it.name == "impulse")[0]
    let listed = s.db
      .scalar(
        Option[float],
        sqlOf("select ") & value.sql &
          sqlOf(" from activity a where a.id = :id").with("id", ride),
      )
      .get(0.0)
    check listed > 0
    check abs(selectedImpulses(s).lumps.mapIt(it.value).foldl(a + b, 0.0) - listed) <
      1e-9
    let m = load(s.db, s.userId, Model)[0]
    proc added(): seq[float] =
      @[
        lumpsOf(s.db, m).mapIt(it.value).foldl(a + b, 0.0),
        rideImpulse(s.db, ride, m).get(0.0),
      ]

    s.db.execute(
      "insert into ff_model_pattern(model_id, pattern) values (:m, 'x:yes')", m = m.id
    )
    check added().allIt(abs(it - listed) < 1e-9)
    s.db.execute(
      "update ff_model_pattern set pattern = 'x:no' where model_id = :m", m = m.id
    )
    check added() == @[0.0, 0.0] # (the model does not count it)
