import std/[options, os, tables, unittest]
import db_connector/db_sqlite
import nimchoo/core/globals
import nimchoo/pkg/resource/db/[given, statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/[command, kept, sectorkind, work]
import nimchoo/pkg/activity/sectors/[byname, edit, listing, ordinal, shown]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[climbdata, climbrows, rooms, testglobals]

let dir = getTempDir() / "nch-test-climbs-edit"

proc fresh(name: string, climbs: openArray[(string, float)]): string =
  ## A database with sectors: (name, gain), "" for one not yet named.
  removeDir(dir / name)
  createDir(dir / name)
  result = dir / name / "x.db"
  let s = openSession(result, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  for (n, gain) in climbs:
    s.db.execute(
      """insert into sector(length_m, name, route)
      values (2000, :name, GeomFromText('LINESTRING Z(-70 -33 100, -70.01 -33 200)', 4326))""",
      name = (if n.len == 0: none(string) else: some(n)),
    )
    s.db.climbOfLast(gain, 5.0)
    assignNumber(s, lastInsertId(s.db))
      # (the number a climb gets when it is named: in the order made)

proc climbs(db: string, args: varargs[string]): int =
  command.run(testGlobals(db), @args)

proc q(db, sqlText: string, T: typedesc): T =
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.scalar(T, sqlText)

proc shown(db: string): seq[string] =
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  let names = shownNames(s)
  for id in foundClimbs(s, climbCriteria()).ids:
    result.add names[id]

suite "nch climbs: names, and the list of all":
  test "listing, and nothing to list":
    let empty = fresh("none", [])
    check climbs(empty, "--all") == exitOk
    let db =
      fresh("list", [("Farellones", 300.0), ("Cuesta", 100.0), ("cuesta", 200.0)])
    check climbs(db, "--all") == exitOk
    check shown(db) == @["Farellones", "cuesta₂", "Cuesta₁"]
    check climbs(db) == exitOk # (nothing selected: said, not an error)
  test "rename by the name as shown; the group closes up; the name is kept":
    let db =
      fresh("rename", [("Cuesta", 100.0), ("Cuesta", 200.0), ("Farellones", 300.0)])
    check shown(db) == @["Farellones", "Cuesta₂", "Cuesta₁"]
    check climbs(db, "--names", "cuesta₁", "--rename", "Old road") == exitOk
      # (case does not matter)
    check q(db, "select name from sector where id = 1", string) == "Old road"
    check q(db, "select manual from sector where id = 1", int) == 1
    check shown(db) == @["Farellones", "Cuesta", "Old road"]
  test "a number is never given twice: not after its climb is renamed away or deleted, nor when it comes back; until every climb is deleted":
    let db = fresh("again", [("Cuesta", 100.0), ("Cuesta", 200.0), ("Cuesta", 300.0)])
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    proc add(name: string): int =
      s.db.execute(
        "insert into sector(length_m, name) values (1000, :name)", name = name
      )
      s.db.climbOfLast(50.0, 5.0)
      let id = lastInsertId(s.db)
      assignNumber(s, id)
      s.db.scalar(int, "select name_n from sector where id = :id", id = id)

    rename(s, 3, "Other") # (Cuesta₃, the highest, goes)
    check add("cuesta") == 4 # (before: 3 again)
    s.db.execute("delete from sector where id = 4")
    check add("Cuesta") == 5
    rename(s, 3, "Cuesta") # (back again: a new number, not its old one)
    check s.db.scalar(int, "select name_n from sector where id = 3") == 6
    check add("Elsewhere") == 1 # (each name has its own)
    clearClimbs(s) # (every climb deleted: the numbers start again, as in a new database)
    check add("Cuesta") == 1
  test "names that differ only in accents or capitals are one group, with the number kept":
    let db =
      fresh("accents", [("Ñuñoa", 100.0), ("ñuñoa", 200.0), ("Nunoa", 300.0)])
    check shown(db) == @["Nunoa₃", "ñuñoa₂", "Ñuñoa₁"]
    check climbs(db, "--names", "ÑUÑOA₂", "--rename", "Other") == exitOk
    check q(db, "select name from sector where id = 2", string) == "Other"
  test "a shared name needs its number; a name that is not there is an error; nothing changes":
    let db = fresh("errors", [("Cuesta", 100.0), ("Cuesta", 200.0)])
    check climbs(db, "--names", "Cuesta", "--rename", "X") == exitFailure
    check climbs(db, "--names", "Nowhere", "--rename", "X") == exitFailure
    check q(db, "select count(*) from sector where manual = 1", int) == 0
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let both = @[1'i64, 2]
    check theOne(s, both, "Cuesta").isNone # (it could be either)
    check theOne(s, both, "Cuesta₁") == some(1'i64) and
      theOne(s, both, "cuesta 2") == some(2'i64) and
      theOne(s, both, "CUESTA1") == some(1'i64) # (typed any way)
  test "a name that is the whole of what is typed is the one, though others hold it":
    let db = fresh("whole", [("near Cuesta", 100.0), ("Cuesta", 200.0)])
    check climbs(db, "--names", "cuesta", "--rename", "X") == exitOk
    check shown(db) == @["X", "near Cuesta"]
  test "a climb is known by its ends, whatever its name or state; the nearest, and none too far":
    let db = fresh("ends", [("Cuesta", 100.0)])
    const (start, finish) = ("-33.0001,-70", "-33,-70.0101") # (11 m and 9 m off)
    check climbs(db, "--ends", start, finish, "--rename", "Mine") == exitOk
    check climbs(db, "--ends", start, finish, "--retire") == exitOk
    check climbs(db, "--ends", start, finish, "--rename", "Again") == exitOk
    check q(db, "select name || retired from sector", string) == "Again1"
    check climbs(db, "--ends", finish, start, "--rename", "Down") == exitOk
      # (the other way: none is found, which is no error)
    check climbs(db, "--ends", "-33.001,-70", finish, "--rename", "Far") == exitOk
    check q(db, "select name from sector", string) == "Again"
    check climbs(db, "--ends", start, "--retire") == exitUsage # (one position)
  test "what is given is kept, by where the climb starts and finishes, and goes when it is taken back":
    let db = fresh("kept", [("Cuesta", 100.0)])
    let ends = @["climbs", "--ends", "-33.000000,-70.000000", "-33.000000,-70.010000"]
    check climbs(db, "--names", "Cuesta", "--rename", "Mine") == exitOk
    check climbs(db, "--names", "Mine", "--retire") == exitOk
    check commandsOf(db) == @[ends & @["--rename", "Mine"], ends & @["--retire"]]
    # (worked out another way, it finishes 9 m further on: the lines are still its own)
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute(
      "update sector set route = GeomFromText('LINESTRING Z(-70 -33 100, -70.0101 -33 200)', 4326)"
    )
    s.close()
    check climbs(db, "--retired", "--rename", "Yours") == exitOk
    check commandsOf(db).len == 2
    check climbs(db, "--retired", "--unretire") == exitOk
    check climbs(db, "--names", "Yours", "--auto") == exitOk
    check commandsOf(db).len == 0
  test "a segment of the name is not a climb: --names does not find it":
    let db = fresh("segment-named", [("Cuesta", 100.0)])
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    s.db.execute("insert into sector(length_m, name) values (1000, 'Mirador')")
    s.db.execute(
      "insert into segment(sector_id, path) values (last_insert_rowid(), '1')"
    )
    s.close()
    check climbs(db, "--names", "Mirador", "--rename", "X") == exitFailure
    check q(db, "select name from sector where name = 'Mirador'", string) == "Mirador"
  test "a name that looks numbered is refused":
    let db = fresh("numbered", [("Cuesta", 100.0)])
    check climbs(db, "--names", "Cuesta", "--rename", "Cuesta₂") == exitUsage
    check q(db, "select name from sector", string) == "Cuesta"
  test "--auto hands the climb back to the program":
    let db = fresh("auto", [("Cuesta", 100.0)])
    check climbs(db, "--names", "Cuesta", "--rename", "Mine") == exitOk
    check q(db, "select manual from sector", int) == 1
    check climbs(db, "--names", "Mine", "--auto") == exitOk
    check q(db, "select coalesce(name, '-') from sector", string) == "-"
      # (to be named again: null, and offline it is not done now)
    check q(db, "select manual from sector", int) == 0
  test "--user is allowed (it says whose selection and whose best time); the changes are shared":
    let db = fresh("user", [("Cuesta", 100.0)])
    check command.run(testGlobals(db, user = "default"), @["--all"]) == exitOk
    check command.run(
      testGlobals(db, user = "default"), @["--names", "Cuesta", "--rename", "Mine"]
    ) == exitOk
  test "a manual name survives the program's naming":
    let db = fresh("survive", [("", 100.0)])
    check climbs(db, "--ends", "-33,-70", "-33,-70.01", "--rename", "Mine") == exitOk
    check q(db, "select count(*) from sector where name is null", int) == 0
      # (nothing left for the program)

suite "climbs and the landmarks":
  test "a landmark changed forgets the names found of the climbs that top out in it, not those given by hand, nor others":
    let db = fresh("landmark", [("Cuesta", 100.0), ("Cuesta", 90.0), ("Mine", 80.0)])
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    rename(s, 3, "Mine")
    climbNamesChange.forget(s, -70.01, -33.0, 500.0) # (the top of every climb)
    check s.db.scalar(int, "select count(*) from sector where name is null") == 2
    check s.db.scalar(string, "select name from sector where id = 3") == "Mine"
    climbNamesChange.forget(s, -71.0, -34.0, 500.0) # (far away: nothing)
    check s.db.scalar(int, "select count(*) from sector where name is null") == 2
    check climbNamesChange.task == "climb-names"
  test "a name found again the same keeps its number; another is numbered as a new name":
    let db = fresh("again", [("Cuesta", 100.0), ("Cuesta", 90.0)])
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    forgetFoundNames(s, @[1'i64, 2])
    setFoundName(s, 2, "Cuesta")
    check s.db.scalar(int, "select name_n from sector where id = 2") == 2
    setFoundName(s, 1, "Curva 14")
    check s.db.scalar(int, "select name_n from sector where id = 1") == 1
    check s.db.scalar(int, "select count(*) from sector where name_was is not null") == 0
    setFoundName(s, 1, "Cuesta")
      # (no name forgotten: a change of name is numbered again)
    check s.db.scalar(int, "select name_n from sector where id = 1") == 3

suite "nch climbs: retiring":
  test "a retired climb is left out of the searches but keeps its place in the numbering; --retired finds it, --unretire shows it again":
    let db = fresh(
      "retire",
      [("Cuesta", 100.0), ("Cuesta", 200.0), ("Cuesta", 300.0), ("Farellones", 400.0)],
    )
    check shown(db) == @["Farellones", "Cuesta₃", "Cuesta₂", "Cuesta₁"]
    check climbs(db, "--names", "Cuesta₂", "--retire") == exitOk
    check shown(db) ==
      @["Farellones", "Cuesta₃", "Cuesta₁"] # (the gap shows: no ₂)
    check q(db, "select retired from sector where id = 2", int) == 1
    check q(db, "select count(*) from sector", int) == 4 # nothing is deleted
    let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check foundClimbs(s, climbCriteria(retired = true)).ids == @[2'i64]
    check countRetired(s, climbKind) == 1
    check theOne(s, @[1'i64, 2], "Cuesta₂") == some(2'i64)
      # (it can still be found by its name)
    check climbs(db, "--retired") == exitOk
    check climbs(db, "--retired", "--names", "cuesta", "--unretire") == exitOk
    check shown(db) == @["Farellones", "Cuesta₃", "Cuesta₂", "Cuesta₁"]
  test "--select that finds nothing fails, and the selection stays as it was":
    let db = fresh("selnothing", [("Cuesta", 100.0), ("Farellones", 400.0)])
    check climbs(db, "--names", "farellones", "--select") == exitOk
    check climbs(db, "--gain", "9000m..", "--select") == exitFailure
    check climbs(db, "--gain", "9000m..") == exitOk
      # (only listed: nothing meets the criteria)
    check q(db, "select count(*) from sector_selection", int) == 1

  test "retiring with no criteria retires the selection, which may hold retired climbs; acting again changes nothing":
    let db = fresh("retiresel", [("Cuesta", 100.0), ("Farellones", 400.0)])
    check climbs(db, "--names", "farellones", "--select") == exitOk
    check climbs(db, "--retire") == exitOk
    check shown(db) == @["Cuesta"]
    check climbs(db) == exitOk # (the selection still lists it)
    check climbs(db, "--retire") == exitOk # (already retired: nothing to do)
    check q(db, "select count(*) from sector where retired = 1", int) == 1
