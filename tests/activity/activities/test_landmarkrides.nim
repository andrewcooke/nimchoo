import std/[options, strutils, unittest]
import nimchoo/core/[globals, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/[landmarks, rides]
import nimchoo/pkg/reference/names/command as landmarksCommand
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[rideworld, testglobals]

suite "landmarks and the rides: return, and the names a landmark changes":
  test "the point of return of the one selected ride; none for no selection, or two":
    let w = world("return", fthr = false)
    let g = testGlobals(w.db)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let r = selectedReturn(g, s)
    check r.kind == rkFound and r.ride.startsWith("2018-08-27")
    s.db.execute("delete from activity_selection")
    let none = selectedReturn(g, s)
    check none.kind == rkNone and none.why.text.contains("there are 0")
  test "a landmark made at return names the rides through it again; without a ride selected it fails and makes nothing":
    let w = world("returnrename", fthr = false)
    let g = testGlobals(w.db)
    block:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      s.db.execute("update activity_all set name = 'Old name'")
      s.close()
    check landmarksCommand.run(g, @["--add", "Curva 14", "--at", "return"]) == exitOk
    block:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      defer:
        s.close()
      check findLandmark(s.store, "Curva 14").isSome
      check s.db.scalar(int, "select count(*) from activity where name = 'Old name'") ==
        0 # (offline: forgotten, and left for a run that can name them)
      s.db.execute("delete from activity_selection")
    check landmarksCommand.run(g, @["--add", "Curva 15", "--at", "return"]) ==
      exitFailure
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check findLandmark(s.store, "Curva 15").isNone
  test "a landmark that no ride passes through leaves the names alone":
    let w = world("farlandmark", fthr = false)
    let g = testGlobals(w.db)
    block:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      s.db.execute("update activity_all set name = 'Old name'")
      s.close()
    check landmarksCommand.run(g, @["--add", "Far", "--at", "10,10"]) == exitOk
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check s.db.scalar(int, "select count(*) from activity where name = 'Old name'") ==
      s.db.scalar(int, "select count(*) from activity")
  test "deleting a landmark names the rides through it again":
    let w = world("deleterename", fthr = false)
    let g = testGlobals(w.db)
    check landmarksCommand.run(g, @["--add", "Curva 14", "--at", "return"]) == exitOk
    block:
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      s.db.execute("update activity_all set name = 'Curva 14 and back'")
      s.close()
    check landmarksCommand.run(g, @["--names", "Curva 14", "--delete", "-y"]) == exitOk
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check findLandmark(s.store, "Curva 14").isNone
    check s.db.scalar(
      int, "select count(*) from activity where name = 'Curva 14 and back'"
    ) == 0
  test "a landmark renamed or moved names the rides through it again":
    let w = world("editrename", fthr = false)
    let g = testGlobals(w.db)
    check landmarksCommand.run(g, @["--add", "Curva 14", "--at", "return"]) == exitOk
    for change in [@["--rename", "Curva Catorce"], @["--at", "0,0"]]:
      block:
        let s =
          openSession(w.db, allFragments, access = allAccess, extensions = extensions)
        s.db.execute("update activity_all set name = 'Curva 14 and back'")
        s.close()
      let name = (if change[0] == "--at": "Curva Catorce" else: "Curva 14")
      check landmarksCommand.run(g, @["--edit", name] & change) == exitOk
      let s =
        openSession(w.db, allFragments, access = allAccess, extensions = extensions)
      check s.db.scalar(
        int, "select count(*) from activity where name = 'Curva 14 and back'"
      ) == 0 # (offline: forgotten, and left for a run that can name them)
      s.close()
