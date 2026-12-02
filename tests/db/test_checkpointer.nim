## The checkpointer: a thread that copies the write-ahead log back into the database while a long import writes (the
## import turns SQLite's own checkpoints off meanwhile).

import std/[os, strutils, unittest]
import nimchoo/core/fragment
import nimchoo/packages/db/[checkpointer, statement, store]
import ../support/patience

let dir = freshDir(getTempDir() / "nch-test-checkpointer")

suite "database: the checkpointer":
  test "nothing to do for a database in memory; started and stopped for a file, twice is harmless":
    var none = startCheckpointer(":memory:")
    check not none.running
    none.stop()
    var c = startCheckpointer(dir / "idle.db")
    check c.running
    c.stop()
    check not c.running
    c.stop()
  test "a log grown past its threshold is copied back into the database, by the thread alone":
    let path = dir / "busy.db"
    let s = openStore(
      path, @[Fragment(name: "t/001.sql", sql: "create table t(x blob) strict;")]
    )
    defer:
      s.close()
    s.setAutoCheckpoint(0)
      # (as an import does: only the checkpointer copies the log back)
    s.writing:
      for i in 1 .. 40:
        s.db.execute("insert into t(x) values (zeroblob(400000))") # (16 MB in all)
    let before = getFileSize(path)
    var c = startCheckpointer(path)
    check withLongerWaits(
      500,
      proc(waitMs: int): bool =
        sleep(waitMs)
        getFileSize(path) > before + 8_000_000,
    )
    c.stop()
