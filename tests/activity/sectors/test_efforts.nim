## Matching the rides to the sectors (sectors/efforts.nim): each ride against each sector once, whichever came first.

import std/[sequtils, unittest]
import nimchoo/core/[extension, globals, line]
import nimchoo/pkg/library/ui/vocabulary
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/[step, upkeep]
import nimchoo/pkg/activity/climbs/work
import nimchoo/pkg/activity/sectors/efforts
from nimchoo/registry import extensions
import ../../support/[climbdata, shims, styles, userdata]

let ctx = quietContext(Globals(offline: true))

func done(m: Matched): (int, int) =
  ## How many activities were matched, and how many efforts they were given.
  (m.activities, m.efforts)

suite "sectors: matching the rides":
  test "a ride imported after a sector is matched by the task, and only once":
    let s = fresh("efforts-later")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    addRide(s, "default", "two", 2_000_000, 4.0, eastbound(4.0))
    check ensureEfforts(s).done == (1, 1)
    check s.count("effort") == 2 and s.count("efforts_done") == 2
    check ensureEfforts(s).done == (0, 0)

  test "a sector made after the rides is matched against every ride already matched, as it is made":
    let s = fresh("efforts-earlier")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 4.0, eastbound(4.0))
    check ensureEfforts(s).done == (2, 0) # (no sectors yet)
    check ensureClimbs(s) == Worked(activities: 2, sectors: 1, efforts: 2)
    check s.db.scalar(int, "select count(distinct activity_id) from effort") == 2

  test "a ride not yet matched gets no effort when a sector is made, and its climbs wait for the matching":
    let s = fresh("efforts-unmatched")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard ensureEfforts(s)
    addRide(s, "default", "two", 2_000_000, 4.0, eastbound(4.0))
    check ensureClimbs(s) == Worked(activities: 1, sectors: 1, efforts: 1, unmatched: 1)
    check s.count("effort") == 1
    check ensureEfforts(s).done == (1, 1)
    check ensureClimbs(s) == Worked(activities: 1)

  test "a retired ride is matched again when it is shown again":
    let s = fresh("efforts-retired")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    discard workOut(s)
    s.db.execute("update activity_all set retired = 1")
    check s.count("effort") == 0 and s.count("efforts_done") == 0
    s.db.execute("update activity_all set retired = 0")
    check ensureEfforts(s).done == (1, 1)

  test "the task says what it matched; with nothing to do it says nothing":
    let s = fresh("efforts-task")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "two", 2_000_000, 5.0, eastbound(5.0))
    let first = effortsTask.run(s, ctx)
    check first.mapIt(it.text) ==
      @["matched 2/2 activities · efforts 0 (no climbs or segments)"]
        # (there were none to match against: said why, in `hide`)
    check styleOf(first[0].line[^1]) == "hide"
    check effortsTask.run(s, ctx).len == 0
    let names = extensions.get(upkeepPoint).mapIt(it.name)
    check names.find("efforts") in 0 ..< names.find("climbs")

  test "the line that follows the work":
    let p =
      matchingProgress(120, 1986, Matched(activities: 120, efforts: 40, sectors: 9))
    check progressLine(p, false).text == "matching 120/1,986 activities · efforts 40"
    check progressLine(matchingProgress(1, 1, Matched(activities: 1)), true).text ==
      "matched 1/1 activity · efforts 0 (no climbs or segments)"
