## The impulse of a ride as a section of the summary (ff/summarysection.nim).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/ff/kept
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, rideworld, shims]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "impulse")[0]

suite "ff: the impulse of a ride in the summary":
  teardown:
    useTestCache()
  test "the first selected model's headline, then a row a model, the selected first":
    let w = world("impulse-section")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check section.needs == @["impulses"]
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    s.db.execute(
      "insert into ff_model(name, folded, gamma, zero, one, fitness_decay_d, fatigue_decay_d, fitness_scale, fatigue_scale, max_gap_s) select 'another', 'another', gamma, zero, one, fitness_decay_d, fatigue_decay_d, fitness_scale, fatigue_scale, max_gap_s from ff_model where name = 'default'"
    )
    s.db.execute(
      "insert into ff_model_pattern(model_id, pattern, folded) select id, 'sport:none', 'sport:none' from ff_model where name = 'another'"
    )
    let ride = s.db.scalar(int64, "select min(activity_id) from impulse")
    let forms = section.read(s, extensions, ride)
    check forms.len == 2
    let lines = forms[0].mapIt(it.plainText)
    check lines[0].startsWith("impulse ") and ": fitness " in lines[0] and
      ", fatigue " in lines[0] and ", form " in lines[0] and "(+" in lines[0]
    check lines[1].startsWith("model") and lines.len == 4
    check lines[2].startsWith("default") and lines[3].startsWith("another")
    check lines[3].startsWith("another-")
      # (another counts no ride of this sport: no impulse)
    check forms[1].len == 3 # (compact: no headings)
  test "nothing for a ride with no impulse":
    let w = world("impulse-section-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(int64, "select min(id) from activity")
    check section.read(s, extensions, ride).len == 0 # (the task has not run)
