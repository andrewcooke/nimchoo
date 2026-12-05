import ../support/[rideworld, testglobals]
import std/[options, strutils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/packages/db/statement
import nimchoo/packages/user/session
from nimchoo/registry import allFragments, allAccess
import nimchoo/packages/names/command as landmarksCommand
import nimchoo/packages/names/[landmarks, rides]

suite "landmarks and the rides: return and --rename":
  test "the point of return of the one selected ride; none for no selection, or two":
    let w = world("return", fthr = false)
    let g = testGlobals(w.db)
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
    let r = landmarkRides(g).pointOfReturn(s)
    check r.kind == rkFound and r.ride.startsWith("2018-08-27")
    s.db.execute("delete from activity_selection")
    let none = landmarkRides(g).pointOfReturn(s)
    check none.kind == rkNone and none.why.text.contains("there are 0")
  test "a landmark at return, with --rename: the ride is named again; without a ride selected it fails and makes nothing":
    let w = world("returnrename", fthr = false)
    let g = testGlobals(w.db)
    block:
      let s = openSession(w.db, allFragments, access = allAccess)
      s.db.execute("update activity set name = 'Old name'")
      s.close()
    check landmarksCommand.run(g, @["--add", "Curva 14", "--at", "return", "--rename"]) ==
      exitOk
    block:
      let s = openSession(w.db, allFragments, access = allAccess)
      defer:
        s.close()
      check findLandmark(s.store, "Curva 14").isSome
      check s.db.scalar(int, "select count(*) from activity where name = 'Old name'") ==
        0 # (offline: forgotten, and left for the next import to name)
      s.db.execute("delete from activity_selection")
    check landmarksCommand.run(g, @["--add", "Curva 15", "--at", "return"]) ==
      exitFailure
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
    check findLandmark(s.store, "Curva 15").isNone
  test "deleting a landmark with --rename names the rides through it again":
    let w = world("deleterename", fthr = false)
    let g = testGlobals(w.db)
    check landmarksCommand.run(g, @["--add", "Curva 14", "--at", "return"]) == exitOk
    block:
      let s = openSession(w.db, allFragments, access = allAccess)
      s.db.execute("update activity set name = 'Curva 14 and back'")
      s.close()
    check landmarksCommand.run(g, @["--delete", "Curva 14", "--rename", "-y"]) == exitOk
    let s = openSession(w.db, allFragments, access = allAccess)
    defer:
      s.close()
    check findLandmark(s.store, "Curva 14").isNone
    check s.db.scalar(
      int, "select count(*) from activity where name = 'Curva 14 and back'"
    ) == 0
