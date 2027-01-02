## What was given by hand comes back when the database is made again: the script of settings (`db/given`), run before
## and after an import (`nimchoo/head.nim`), through every command that keeps something in it.

import std/[os, sequtils, strutils, unittest]
import nimchoo/core/globals
import nimchoo/pkg/resource/db/[given, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/head
from nimchoo/registry import allAccess, allFragments, extensions
import ./support/[choochoo, env]

const ride = testSource / "personal/2018-08-27-rec.fit"

let dir = getTempDir() / "nch-test-giving"
removeDir(dir)
createDir(dir / "files/once")
createDir(dir / "files/again")

proc nch(db: string, args: varargs[string]): int =
  runNch(@["--db", db, "--no-network"] & @args)

proc given(db: string): seq[string] =
  ## What the database holds of what was given by hand.
  let s = openSession(db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  proc all(sqlText: string): seq[string] =
    s.db.query(string, sqlText)

  result = all(
    "select name || ' ' || coalesce(fthr_bpm, '') from user left join user_profile on user_id = id"
  )
  result.add all("select name || ' ' || radius_m from landmark")
  result.add all(
    "select u.name || ' impulse ' || i.name || ' ' || gamma from impulse i join user u on u.id = i.user_id order by 1"
  )
  result.add all(
    "select u.name || ' model ' || m.name || ' ' || i.name || ' ' || decay_d from model m join impulse i on i.id = m.impulse_id join user u on u.id = m.user_id order by 1"
  )
  result.add all(
    "select f.name || ' ' || a.retired from activity_all a join file f on f.id = a.file_id order by 1"
  )
  result.add all("select distinct name from tag order by name")
  result.add all("select name || ' ' || retired from sector where manual or retired")

suite "what was given by hand":
  test "it comes back after an import into a new database, and stays when it is repeated":
    let db = dir / "x.db"
    # (the same ride twice: a byte after the end of a file is another file, with the same start)
    writeFile(dir / "files/once/ride.fit", readFile(ride))
    writeFile(dir / "files/again/twin.fit", readFile(ride) & "\0")
    let files = dir / "files"
    check nch(db, "import", "-q", files) == exitOk
    check nch(db, "users", "--edit", "default", "--fthr", "154") == exitOk
    check nch(db, "landmarks", "--add", "Here", "--at", "-33.4,-70.6", "--size", "2km") ==
      exitOk
    check nch(db, "models", "--edit", "fitness", "--decay", "50d") == exitOk
    check nch(db, "models", "--add", "mine", "--base", "fitness", "--tags", "sport:*") ==
      exitOk
    check nch(db, "models", "--names", "fatigue", "--delete", "-y") == exitOk
    check nch(db, "activities", "--paths", "twin.fit", "--retire") == exitOk
    check nch(db, "tags", "--all", "--add", "hard", "wet") == exitOk
    check nch(db, "tags", "--names", "sport:*", "--delete", "-y") == exitOk
    check nch(db, "tags", "--names", "wet", "--rename", "rain") == exitOk
    check nch(db, "impulses", "--edit", "default", "--rename", "hard", "--gamma", "2.5") ==
      exitOk # (what every user starts with, and the models made from it follow)
    check nch(db, "users", "--add", "bob") == exitOk
    check nch(db, "--user", "bob", "models", "--add", "week", "--base", "fatigue") ==
      exitOk
    let before = given(db)
    check before.filterIt(" impulse " in it or " model " in it) ==
      @[
        "bob impulse default 2.0", "default impulse hard 2.5",
        "bob model fatigue default 7.0", "bob model fitness default 42.0",
        "bob model week default 7.0", "default model fitness hard 50.0",
        "default model mine hard 50.0",
      ]
    check "twin.fit 1" in before and "ride.fit 0" in before
    check "hard" in before and "rain" in before and "wet" notin before
    let script = readFile(scriptPath(db))
    check nch(db, "db", "--delete", "-y") == exitOk
    check fileExists(scriptPath(db))
    check nch(db, "import", "-q", files) == exitOk
    check given(db) == before
    check nch(db, "import", "-q", files) == exitOk
    check given(db) == before
    check readFile(scriptPath(db)) == script
  test "what is undone does not come back":
    let db = dir / "undone.db"
    check nch(db, "import", "-q", dir / "files/once") == exitOk
    check nch(db, "activities", "--all", "--retire") == exitOk
    check nch(db, "activities", "--retired", "--unretire") == exitOk
    check nch(db, "tags", "--all", "--add", "hard") == exitOk
    check nch(db, "tags", "--names", "hard", "--delete", "-y") == exitOk
    check nch(db, "impulses", "--add", "mine", "--base", "default") == exitOk
    check nch(db, "models", "--add", "mine", "--impulse", "mine", "--decay", "9d") ==
      exitOk
    check nch(db, "impulses", "--names", "mine", "--delete", "-y") == exitOk
    check nch(db, "landmarks", "--add", "Here", "--at", "-33.4,-70.6") == exitOk
    check nch(db, "landmarks", "--names", "here", "--delete", "-y") == exitOk
    check commandsOf(db).len == 0
  test "a line that fails does not stop the others, nor the import; one about a ride that is not there waits":
    let db = dir / "broken.db"
    writeFile(
      scriptPath(db),
      "nch nonesuch\nnch users --edit nobody --fthr 150bpm\n" &
        "nch activities --retire --starts 2001-01-01T00:00:00Z\n" &
        "nch climbs --ends 1,2 3,4 --rename X\nnch landmarks --add Here --at 1,2 --size 1km\n",
    )
    let log = getEnv("NCH_LOG")
    let was = (if fileExists(log): readFile(log).len else: 0)
    check nch(db, "import", "-q", dir / "files/once") == exitOk
    check "Here 1000.0" in given(db)
    let said = readFile(log)[was .. ^1].splitLines.filterIt("settings given" in it)
    check said.len == 2 and said.allIt("5 settings given again, 2 waiting" in it)
  test "the usage of import runs nothing":
    let db = dir / "usage.db"
    writeFile(scriptPath(db), "nch users --edit default --fthr 150bpm\n")
    check nch(db, "import", "--help") == exitOk
    check not fileExists(db)
