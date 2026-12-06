import std/[os, unittest]
import nimchoo/core/[ask, globals]
import nimchoo/pkg/resource/db/params
import nimchoo/pkg/resource/db/command as dbCommand
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/testglobals

let dir = getTempDir() / "nch-test-dbcommand"

proc fresh(name: string): string =
  removeDir(dir / name)
  createDir(dir / name)
  dir / name / "x.db"

suite "nch db":
  test "no arguments says where, and changes nothing; no database is not made":
    let d = fresh("show")
    check dbCommand.run(testGlobals(d), @[]) == exitOk
    check not fileExists(d)
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    check dbCommand.run(testGlobals(d), @[]) == exitOk
    check fileExists(d)
  test "--delete without -y does nothing":
    let d = fresh("noforce")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    check dbCommand.run(testGlobals(d), @["--delete", "--no"]) == exitFailure
    check fileExists(d)
  test "--delete -y removes the file and its journal files":
    let d = fresh("force")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    writeFile(d & "-journal", "")
    check dbCommand.run(testGlobals(d), @["--delete", "-y"]) == exitOk
    check not fileExists(d) and not fileExists(d & "-journal")
  test "-y accepts the question, and the file goes":
    check parseArgs(@["--delete", "-y"]).yOrN == ynYes and
      parseArgs(@["--delete"]).yOrN == ynAsk and
      parseArgs(@["--delete", "--no"]).yOrN == ynNo
    let d = fresh("twice")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    check dbCommand.run(testGlobals(d), @["--delete", "-y"]) == exitOk
    check not fileExists(d)
  test "no database: nothing to delete, and nothing is made":
    let d = fresh("none")
    check dbCommand.run(testGlobals(d), @["--delete", "-y"]) == exitOk
    check not fileExists(d)
  test "bad arguments":
    let d = fresh("bad")
    check dbCommand.run(testGlobals(d), @["--nonesuch"]) == exitUsage
    check dbCommand.run(testGlobals(d), @["x"]) == exitUsage
    check dbCommand.run(testGlobals(d), @["--help"]) == exitOk
  test "on a real database it says what it holds, and writes nothing":
    let d = fresh("tables")
    openSession(d, allFragments, access = allAccess, extensions = extensions).close()
    let before = getLastModificationTime(d)
    check dbCommand.run(testGlobals(d), @[]) == exitOk
    check getLastModificationTime(d) == before
