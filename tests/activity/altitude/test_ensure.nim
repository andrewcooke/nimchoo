## `ensureTerrain`, the entry the climbs command and the import use: nothing to do, or the heights the rides lack,
## with the rides that wait for a tile said.  (Through the real downloads, offline: the tiles are not in the test cache.)

import std/[options, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/vocabulary
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/altitude/[ensure, fill]
import ../../support/[climbdata, env, testglobals]

suite "terrain, as the commands ask for it":
  test "nothing lacking: nothing done, nothing said":
    let s = fresh("ensure-none")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0)) # (with its terrain)
    var said: seq[Line]
    let say = proc(l: Line) {.closure, raises: [].} =
      said.add l
    let e = ensureTerrain(testGlobals(s.store.path), s.store, "climbs", say)
    check e.filled.rides == 0 and e.why.isNone and waitingText(e).isNone and
      said.len == 0
  test "a ride whose tile cannot be had (offline) waits, and the warning says how many and why":
    let s = fresh("ensure-offline")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0), withTerrain = false)
    let quiet = proc(l: Line) {.closure, raises: [].} =
      discard
    let e = ensureTerrain(testGlobals(s.store.path), s.store, "climbs", quiet)
    check e.filled.waiting == 1 and lacking(s.store).len == 1
    let text = waitingText(e).get
    check text.startsWith("no terrain yet for 1 activity: ") and "--no-network" in text
    check progressLine(fillingProgress(3, 1200), false).plainText ==
      "finding the terrain heights of 3/1,200 activities"
  test "no cache directory: the rides wait, as offline, and the warning says why":
    let s = fresh("ensure-nocache")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0), withTerrain = false)
    let quiet = proc(l: Line) {.closure, raises: [].} =
      discard
    withoutCache:
      let e = ensureTerrain(testGlobals(s.store.path), s.store, "climbs", quiet)
      check e.filled.waiting == 1
      check "no cache directory" in waitingText(e).get
