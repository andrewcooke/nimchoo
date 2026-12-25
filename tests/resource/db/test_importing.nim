## Whether an import is running, asked from another process (the lock is a process's: its own does not stop it).

import std/[os, unittest]
import nimchoo/pkg/resource/db/importing
import ../../support/forked

let dir = getTempDir() / "nch-test-importing"
removeDir(dir)
createDir(dir)

suite "db: an import running":
  test "another process sees it from its start to its end, and cannot start one":
    let db = dir / "a.db"
    proc running(): bool =
      forked(
        proc(): int {.raises: [].} =
          ord(importRunning(db))
      ) == 1

    proc startable(): bool =
      forked(
        proc(): int {.raises: [].} =
          ord(startImport(db).alone)
      ) == 1

    check not running() and not fileExists(db & "-import") # (looking makes nothing)
    let (alone, importing) = startImport(db)
    check alone and running() and not startable()
    importing.finish()
    check not running() and startable()

  test "one that ended without saying so is not seen, though its file is there":
    let db = dir / "b.db"
    check forked(
      proc(): int {.raises: [].} =
        ord(startImport(db).alone)
    ) == 1
    check fileExists(db & "-import") and not importRunning(db)
    check startImport(db).alone

  test "a database in memory is no other process's":
    check not importRunning(":memory:") and startImport(":memory:").alone
    check not fileExists(":memory:-import")
