## What `nch` does with its command line (`nimchoo/head.nim`): the options before the command, the dispatch and its exit
## codes, and the log of a run.  (F3 of the fifth review: `src/nch.nim` is a main module, so this was untested.)

import std/[os, sequtils, strutils, unittest]
import ./support/[env, rooms]
import nimchoo/core/[globals, line, optdoc]
import nimchoo/head
import nimchoo/packages/util/args/args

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
        "--db", "--user", "--offline", "--theme", "--drop-on-tie",
        "--install-completion", "--version", "--config", "-h",
      ]
    check usageText(80).anyIt("--theme" in it.plainText)
  test "the exit codes: help and the version succeed; no command, an unknown one or a bad option is a usage error":
    check runNch(@["--help"]) == exitOk
    check runNch(@["--version"]) == exitOk
    check runNch(@[]) == exitUsage
    check runNch(@["--db", db, "nonesuch"]) == exitUsage
    check runNch(@["--nonesuch"]) == exitUsage
  test "an option before the command that the command does not read is refused":
    check runNch(@["--user", "bob", "cache"]) == exitUsage
  test "a command is run with the options before it, and the run is logged":
    let before = (if fileExists(log): readFile(log).len else: 0)
    check runNch(@["--db", db, "--offline", "users"]) == exitOk
    let text = readFile(log)[before .. ^1] # (what this run added)
    check "users     run" in text and "users     exit       0" in text
  test "the globals of a command know the whole registry":
    let g = withRegistry(Globals())
    check "users" in g.commandNames and g.commandNames == allCommands.mapIt(it.name)
