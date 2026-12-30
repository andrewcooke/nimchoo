## The frames of the climbs, the subject, on a map (climbs/mapframes.nim), from the data as they are, declaring the
## tables they read.

import std/[json, os, strutils, unittest]
import nimchoo/core/[access, extension, globals]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/frames
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld]

let dir = getTempDir() / "nch-test-climbs-frames"

suite "climbs frames: the climbs subject":
  test "the climbs follow the data as they are: a rename, a gain (and so a category)":
    let w = world(dir, "live")
    withClimb(w.db)
    chooseSectors(w.db)
    check map(w.db, "climbs") == exitOk
    let path = frameFile(w.cache, "climbs", "climbs")
    for (sql, expected) in [
      ("update sector set name = 'Renamed'", "Renamed"),
      ("update climb set gain_m = 900", "HC"),
    ]:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      s.db.execute(sql)
      s.close()
      check map(w.db, "climbs") == exitOk
      check expected in readFile(path)
  test "an empty climbs selection is said, and nothing is made (no failure)":
    let w = world(dir, "subject-empty")
    withClimb(w.db)
    check map(w.db, "climbs") == exitOk
    check not fileExists(frameFile(w.cache, "climbs", "climbs"))

  test "the climbs of the selection, with their gates, and the routes of the rides up them":
    let w = world(dir, "subject")
    withClimb(w.db)
    chooseSectors(w.db)
    check map(w.db, "climbs", "--frames", "climbs", "routes") == exitOk
    let climbs = parseFile(frameFile(w.cache, "climbs", "climbs"))
    check kinds(climbs) == @["climb"]
    check climbs["features"][0]["properties"]["gates"].len == 2
    check kinds(parseFile(frameFile(w.cache, "routes", "climbs"))) ==
      @["route"] # (ride 1 went up it; ride 2 did not)

  test "each of the climbs subject's frames declares the tables it reads":
    let w = world(dir, "subject-declared")
    withClimb(w.db)
    chooseSectors(w.db)
    var n = 0
    for f in extensions.get(mapFramePoint):
      if f.subject != "climbs":
        continue
      inc n
      checkpoint f.name
      let s = openSession(
        w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
      )
      defer:
        s.close()
      let things = f.selectedOf(s)
      startRecording()
      discard f.make(s, things)
      let read = stopRecording()
      check read.len > 0
      check undeclared(read, f.tables).len == 0
    check n == 2

  test "the climbs subject's frames do not read the activities' selection":
    let w = world(dir, "subject-own")
    withClimb(w.db)
    chooseSectors(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("delete from activity_selection")
    s.close()
    check map(w.db, "climbs", "--frames", "climbs") == exitOk
    check kinds(parseFile(frameFile(w.cache, "climbs", "climbs"))) == @["climb"]
