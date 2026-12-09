import std/[os, strutils, unittest]
import db_connector/db_sqlite
import nimchoo/core/[globals, logfile]
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/reference/names/command as landmarkCommand
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/testglobals

let dir = getTempDir() / "nch-test-landmark-cmd"

proc fresh(name: string): string =
  removeDir(dir / name)
  createDir(dir / name)
  let db = dir / name / "x.db"
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.execute("insert into country(iso, name, geoname_id) values ('CL', 'Chile', 1)")
  for (id, name, cls, code, lon, lat) in [
    (1, "Estero de la Yerba Loca", "H", "STM", -70.364, -33.344),
    (2, "Cerro Yerba Loca", "T", "MT", -70.6, -29.7),
  ]:
    s.db.execute(
      "insert into feature(id, country, name, class, code, population, geom) values (:id, 'CL', :name, :class, :code, 0, MakePoint(cast(:lon as real), cast(:lat as real), 4326))",
      id = id,
      name = name,
      class = cls,
      code = code,
      lon = lon,
      lat = lat,
    )
  db

proc landmark(db: string, args: varargs[string]): int =
  landmarkCommand.run(testGlobals(db), @args)

proc q(db, sqlText: string, T: typedesc): T =
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  s.db.scalar(T, sqlText)

suite "nch landmarks":
  test "listing, with nothing and with something":
    let db = fresh("list")
    check landmark(db) == exitOk
    check landmark(db, "--add", "Casa", "--at", "-33.4,-70.6") == exitOk
    check landmark(db) == exitOk
    check q(db, "select name from landmark", string) == "Casa"
    check q(db, "select radius_m from landmark", float) == 1000.0
  test "a suggestion by name is picked by its number":
    let db = fresh("pick")
    check landmark(db, "--search", "yerba") == exitOk
    # both are 0 population; by name: "Cerro Yerba Loca" is 1, "Estero de la Yerba Loca" is 2
    check landmark(
      db, "--add", "Yerba Loca", "--search", "yerba", "--pick", "2", "--size", "1500m"
    ) == exitOk
    check q(db, "select name from landmark", string) == "Yerba Loca"
    check abs(q(db, "select lon_deg from landmark", float) + 70.364) < 1e-9
    check q(db, "select radius_m from landmark", float) == 1500.0
  test "--at and --near take a place's name: a landmark, else a place of the names loaded":
    let db = fresh("placed")
    check landmark(db, "--add", "Casa", "--at", "-33.4,-70.6") == exitOk
    check landmark(db, "--add", "Cerca", "--at", "casa") == exitOk
    check q(db, "select lon_deg from landmark where name = 'Cerca'", float) == -70.6
    check landmark(db, "--near", "Casa") == exitOk
    check landmark(db, "--add", "Nowhere", "--at", "no such place") == exitFailure
    check q(db, "select count(*) from landmark", int) == 2
  test "a number that is not among the suggestions, and a name used twice, are failures; nothing is made":
    let db = fresh("fail")
    check landmark(db, "--add", "X", "--search", "yerba", "--pick", "9") == exitFailure
    check landmark(db, "--add", "Casa", "--at", "1,1") == exitOk
    check landmark(db, "--add", "casa", "--at", "2,2") == exitFailure
    check q(db, "select count(*) from landmark", int) == 1
  test "suggestions round a position (offline: from the names already loaded)":
    let db = fresh("near")
    check landmark(db, "--near", "-33.344,-70.364") == exitOk
    check landmark(
      db, "--add", "Yerba Loca", "--near", "-33.344,-70.364", "--pick", "1"
    ) == exitOk
    check q(db, "select count(*) from landmark", int) == 1
  test "removing":
    let db = fresh("remove")
    check landmark(db, "--add", "Casa", "--at", "1,1") == exitOk
    check landmark(db, "--names", "nothing", "--delete", "-y") == exitOk
      # (none named: nothing to delete, said)
    check landmark(db, "--names", "casa", "--delete", "--no") == exitFailure
      # (without -y nothing is done)
    check q(db, "select count(*) from landmark", int) == 1
    check landmark(db, "--names", "casa", "--delete", "-y") == exitOk
    check q(db, "select count(*) from landmark", int) == 0
  test "deleting those named, by pattern":
    let db = fresh("remove-many")
    for (name, at) in [("Cerro A", "1,1"), ("Cerro B", "2,2"), ("Casa", "3,3")]:
      check landmark(db, "--add", name, "--at", at) == exitOk
    check landmark(db, "--names", "cerro*") == exitOk
    check landmark(db, "--names", "cerro*", "--delete", "-y") == exitOk
    check q(db, "select group_concat(name) from landmark", string) == "Casa"
  test "editing: a new name, where it is and its size; a name used, or none called that, is a failure":
    let db = fresh("edit")
    check landmark(db, "--add", "Casa", "--at", "1,1") == exitOk
    check landmark(db, "--add", "Otra", "--at", "2,2") == exitOk
    check landmark(db, "--edit", "casa", "--size", "500m") == exitOk
    check q(db, "select radius_m from landmark where name = 'Casa'", float) == 500.0
    check landmark(db, "--edit", "Casa", "--rename", "Hogar", "--at", "3,4") == exitOk
    check q(
      db, "select lon_deg || ',' || lat_deg from landmark where name = 'Hogar'", string
    ) == "4.0,3.0"
    check q(db, "select radius_m from landmark where name = 'Hogar'", float) == 500.0
    check landmark(db, "--edit", "Hogar", "--at", "otra") == exitOk # (a place's name)
    check q(db, "select lon_deg from landmark where name = 'Hogar'", float) == 2.0
    check landmark(db, "--edit", "Hogar", "--rename", "OTRA") == exitFailure
    check landmark(db, "--edit", "nothing", "--size", "500m") == exitFailure
    check q(db, "select count(*) from landmark", int) == 2
  test "a delete finds the landmark first, and says its name as stored":
    let db = fresh("delete-named")
    check landmark(db, "--add", "Casa", "--at", "1,1") == exitOk
    let path = dir / "delete-named" / "nch.log"
    let g = testGlobals(db, log = openLog(path))
    check landmarkCommand.run(g, @["--names", "CASA", "--delete", "-y"]) == exitOk
    g.log.close()
    check "deleted the landmark Casa" in readFile(path)
  test "bad arguments are a usage error":
    let db = fresh("usage")
    check landmark(db, "--add", "X") == exitUsage
    check landmark(db, "--pick", "1") == exitUsage
