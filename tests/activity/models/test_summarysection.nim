## The impulse of a ride as a section of the summary (ff/summarysection.nim).

import std/[sequtils, strutils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/activity/models/[curve, kept, models]
import nimchoo/pkg/activity/tags/tag
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, pieces, rideworld, shims, testglobals]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "ff")[0]

suite "ff: the impulse of a ride in the summary":
  teardown:
    useTestCache()
  test "the ride's impulse and the selected models in the headline, then a row a model, by name":
    let w = world("impulse-section")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check "impulses" in tasksReading(testGlobals(w.db), section.tables)
    discard impulsesTask.run(s, quietContext(Globals(offline: true)))
    s.db.insert(
      s.userId,
      Model(
        name: "another",
        impulse: "default",
        decayD: 1,
        patterns: @[TagPattern("sport:none")],
      ),
    )
    let ride = s.db.scalar(int64, "select id from activity")
    let lines = section.read(s, extensions, ride).linesIn.mapIt(it.plainText)
    check lines[0] == "ff: impulse 64 fatigue 9.1 (+9.1) fitness 1.5 (+1.5)"
      # (63.8 over 7 days and over 42, a little faded by the end of the ride)
    check lines[1].splitWhitespace == @["model", "impulse", "after", "change"]
    check lines[2 .. ^1].mapIt(it.splitWhitespace) ==
      @[
        @["another", "-", "0.0", "+0.0"], # (it counts no ride of this sport)
        @["*fatigue", "64", "9.1", "+9.1"],
        @["*fitness", "64", "1.5", "+1.5"],
      ] # (without colour, the selected models after a `*`)
  test "nothing for a ride with no impulse":
    let w = world("impulse-section-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(int64, "select min(id) from activity")
    check section.read(s, extensions, ride).len == 0 # (the task has not run)
