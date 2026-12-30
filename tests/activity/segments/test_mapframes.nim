## The frames of the segments subject on a map (segments/mapframes.nim): the segments of the selection, their gates and
## the routes of the rides over them; each from the data as they are, each declaring the tables it reads.

import std/[json, os, unittest]
import nimchoo/core/[access, extension, globals]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/map/frames
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, mapworld]

let dir = getTempDir() / "nch-test-segments-frames"

suite "segments frames: the segments subject":
  test "an empty segments selection is said, and nothing is made (no failure)":
    let w = world(dir, "empty")
    check map(w.db, "segments") == exitOk
    check not fileExists(frameFile(w.cache, "segments", "segments"))

  test "the segments of the selection, with their name and length; their gates; the routes of the rides over them":
    let w = world(dir, "subject")
    withSegment(w.db)
    check map(w.db, "segments", "--frames", "segments", "gates", "routes") == exitOk
    let segments = parseFile(frameFile(w.cache, "segments", "segments"))
    check kinds(segments) == @["segment"]
    let p = segments["features"][0]["properties"]
    check p["name"].getStr == "Avenida Holanda" and p["facts"].getStr == "1.8km"
    check p["length_m"].getInt == 1800
    check kinds(parseFile(frameFile(w.cache, "gates", "segments"))).len == 2
    check kinds(parseFile(frameFile(w.cache, "routes", "segments"))) ==
      @["route"] # (ride 1 rode it; ride 2 did not)

  test "of the activities, the segments selected that they rode":
    let w = world(dir, "activities")
    withClimb(w.db)
    withSegment(w.db)
    chooseSectors(w.db)
    check map(w.db, "--frames", "segments") == exitOk
    check kinds(parseFile(frameFile(w.cache, "segments"))) == @["segment"]
  test "what a frame draws is brought up to date first: a segment that is no longer a path ridden most is dropped":
    let w = world(dir, "kept")
    withSegment(w.db) # (a path no one rode)
    check mapKept(w.db, "segments", "--frames", "segments") == exitOk
    check kinds(parseFile(frameFile(w.cache, "segments", "segments"))).len == 0

  test "a chosen climb is not drawn as a segment":
    let w = world(dir, "climb")
    withClimb(w.db)
    withSegment(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "insert into sector_selection(user_id, sector_id, n) values (:userId, 1, 0)",
      userId = s.userId,
    )
    s.close()
    check map(w.db, "segments", "--frames", "segments") == exitOk
    check parseFile(frameFile(w.cache, "segments", "segments"))["features"].len == 1

  test "each of the segments subject's frames declares the tables it reads, and only reads":
    let w = world(dir, "declared")
    withSegment(w.db)
    var n = 0
    for f in extensions.get(mapFramePoint):
      if f.subject != "segments" and f.name != "segments":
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
      let made = f.make(s, things)
      let read = stopRecording()
      check read.len > 0
      check undeclared(read, f.tables).len == 0
      check made.warnings.len == 0
    check n == 4
