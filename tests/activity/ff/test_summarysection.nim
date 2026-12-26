## The impulse of a ride as a section of the summary (ff/summarysection.nim).

import std/[sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/activity/ff/kept
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, pieces, rideworld, shims, testglobals]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "ff")[0]

suite "ff: the impulse of a ride in the summary":
  teardown:
    useTestCache()
  test "the first selected model's headline, then a row a model, by name":
    let w = world("impulse-section")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check "impulses" in tasksReading(testGlobals(w.db), section.tables)
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    s.db.execute(
      "insert into ff_model(name, folded, gamma, zero, one, fitness_decay_d, fatigue_decay_d, fitness_scale, fatigue_scale) select 'another', 'another', gamma, zero, one, fitness_decay_d, fatigue_decay_d, fitness_scale, fatigue_scale from ff_model where name = 'default'"
    )
    s.db.execute(
      "insert into ff_model_pattern(model_id, pattern) select id, 'sport:none' from ff_model where name = 'another'"
    )
    let ride = s.db.scalar(int64, "select min(activity_id) from impulse")
    let lines = section.read(s, extensions, ride).linesIn.mapIt(it.plainText)
    check lines[0].startsWith("ff: impulse ") and ", fitness " in lines[0] and
      ", fatigue " in lines[0] and ", form " in lines[0] and "(+" in lines[0]
    check lines[1].startsWith("model") and lines.len == 4
    check not lines[0].startsWith("ff: impulse -")
      # (default's, not another's, first by name)
    check lines[3].startsWith("*default") and lines[2].startsWith("another")
      # (without colour, the selected model after a `*`)
    check section.read(s, extensions, ride)[1].grid.rows[0].cells[0 .. 1].mapIt(it.text) ==
      @["another", "-"] # (another counts no ride of this sport, so no impulse)
  test "nothing for a ride with no impulse":
    let w = world("impulse-section-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(int64, "select min(id) from activity")
    check section.read(s, extensions, ride).len == 0 # (the task has not run)
