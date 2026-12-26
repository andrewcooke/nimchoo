## What `nch users` keeps in the script of settings (src/nimchoo/pkg/spine/user/keep.nim).

import std/[os, unittest]
import nimchoo/core/globals
import nimchoo/pkg/resource/db/given
import nimchoo/pkg/spine/user/command
import ../../support/testglobals

let dir = getTempDir() / "nch-test-user-keep"
removeDir(dir)
createDir(dir)

proc users(db: string, args: varargs[string]): int =
  command.run(testGlobals(db), @args)

suite "nch users: what is kept":
  test "a line for each user made, and each thing set; what is cleared goes":
    let db = dir / "set.db"
    check users(db, "--edit", "default", "--fthr", "154", "--zones", "68,83,94,105") ==
      exitOk
    check users(db, "--add", "bob", "--fthr", "150", "--default") == exitOk
    check users(db, "--edit", "default", "--default", "--clear-fthr") == exitOk
    check commandsOf(db) ==
      @[
        @["users", "--edit", "default", "--zones", "68,83,94,105"],
        @["users", "--add", "bob"],
        @["users", "--edit", "bob", "--fthr", "150bpm"],
        @["users", "--edit", "default", "--default"],
      ]
  test "a new name is in every line; the user a new database has is given it first":
    let db = dir / "rename.db"
    check users(db, "--edit", "default", "--fthr", "154") == exitOk
    check users(db, "--add", "bob", "--fthr", "150") == exitOk
    check users(db, "--edit", "default", "--rename", "ann") == exitOk
    check users(db, "--edit", "ann", "--rename", "eve") == exitOk
    check users(db, "--edit", "bob", "--rename", "rob") == exitOk
    check commandsOf(db) ==
      @[
        @["users", "--edit", "default", "--rename", "eve"],
        @["users", "--edit", "eve", "--fthr", "154bpm"],
        @["users", "--add", "rob"],
        @["users", "--edit", "rob", "--fthr", "150bpm"],
      ]
    for words in commandsOf(db): # (each can be run again)
      check users(db, words[1 .. ^1]) == exitOk
    check users(db, "--delete", "rob", "-y") == exitOk
    check commandsOf(db).len == 2
  test "a user made again as they are is no error; otherwise it is":
    let db = dir / "again.db"
    check users(db, "--add", "bob", "--fthr", "150") == exitOk
    check users(db, "--add", "bob", "--fthr", "150") == exitOk
    check users(db, "--add", "bob") == exitOk
    check users(db, "--add", "bob", "--fthr", "151") == exitFailure
