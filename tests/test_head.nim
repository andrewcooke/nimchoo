## What `nch` does with its command line (`nimchoo/head.nim`): the options before the command, the dispatch and its exit
## codes, and the log of a run (`src/nch.nim` is a main module, so it is tested through this).

import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[globals, line, optdoc]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/importing
import nimchoo/head
import ./support/[env, forked, rooms]

let dir = getTempDir() / "nch-test-head"
removeDir(dir)
createDir(dir)
let log = getEnv("NCH_LOG")
  # (support/env: never the author's; other tests' runs are logged there too)
let db = dir / "x.db"

suite "nch: the options before the command, and the command":
  test "the head's options are those the usage and completion say":
    let names = headSpec().docs.mapIt(it.names[0])
    check names ==
      @[
        "--db", "--user", "--no-network", "--wait", "-w", "--no-window", "--no-style",
        "--theme", "--install-completion", "--version", "--config", "-h",
      ]
    check usageText(withRegistry(Globals()), 80).anyIt("--theme" in it.plainText)
  test "the exit codes: help, the version and no command (the summary) succeed; an unknown command or a bad option is a usage error":
    check runNch(@["--help"]) == exitOk
    check runNch(@["--version"]) == exitOk
    check runNch(@["--db", db, "--no-network"]) == exitOk
    check runNch(@["--db", db, "nonesuch"]) == exitUsage
    check runNch(@["--nonesuch"]) == exitUsage
    check runNch(@["-w", "--no-window", "--version"]) == exitUsage
      # (they say opposite things)
  test "an option before the command that the command does not read is refused":
    check runNch(@["--user", "bob", "cache"]) == exitUsage
  test "a command is run with the options before it, and the run is logged":
    let before = (if fileExists(log): readFile(log).len else: 0)
    check runNch(@["--db", db, "--no-network", "users"]) == exitOk
    let text = readFile(log)[before .. ^1] # (what this run added)
    check "users     run" in text and "users     exit       0" in text
  test "while an import runs on the database, every command says so and ends; the usage does not":
    let importing = startImport(db)
    check importing.isSome
    proc status(args: seq[string]): int =
      forked(
        proc(): int {.raises: [].} =
          runNch(args)
      )

    let was = getEnv("NCH_DB")
    putEnv("NCH_DB", db) # (not `--db`: some commands refuse it)
    defer:
      putEnv("NCH_DB", was)
    let on = @["--no-network"]
    for c in allCommands:
      check status(on & c.name) == exitFailure
    check status(on) == exitFailure # (`nch` alone)
    check status(on & @["import", "nonesuch.fit"]) == exitFailure
    check status(on & @["users", "--help"]) == exitOk
    check status(@["--db", dir / "y.db", "--no-network", "users"]) == exitOk
      # (another database)
    importing.get.finish()
    check status(on & "users") == exitOk
  test "with --wait a command waits for the import to end, and then runs":
    let other = dir / "z.db"
    let importer = started(
      proc(): int {.raises: [].} =
        let alone = startImport(other).isSome
        sleep(500)
        ord(alone) # (it ends without saying so, as one that is killed)
    )
    while not importRunning(other):
      sleep(5)
    check runNch(@["--db", other, "--no-network", "users"]) == exitFailure
    check runNch(@["--db", other, "--no-network", "--wait", "users"]) == exitOk
    check not importRunning(other)
    check importer.ended == 1
  test "an import says that it runs before it makes the database":
    let made = dir / "new" / "w.db"
    let importer = started(
      proc(): int {.raises: [].} =
        runNch(@["--db", made, "--no-network", "import", dir / "nonesuch.fit"])
    )
    while not fileExists(made):
      sleep(1)
    check fileExists(made & "-import")
    discard importer.ended
    check not importRunning(made)
  test "the globals of a command know the whole registry":
    let g = withRegistry(Globals())
    check "users" in g.commandNames and g.commandNames == allCommands.mapIt(it.name)
