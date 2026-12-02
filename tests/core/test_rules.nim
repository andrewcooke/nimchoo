## Rules of CLAUDE.md that a scan of the source can check (F5 of the fifth review): every module opens with its `##`
## documentation and pushes `raises: []` after its imports, and no module has mutable state of its own outside the places
## the rules name.  A new exception is added here, with the reason, and to CLAUDE.md.

import std/[strutils, unittest]
import ../support/sources

const
  generated = ["src/nimchoo/registry.nim"]
    ## (written by `nimble registry`, documented by it)
  withoutPush = [
    "src/nimchoo/packages/web/workers.nim", # (async code is not `raises: []`)
    "src/nimchoo/packages/util/childasync/childasync.nim", # (the same)
    "src/nimchoo/packages/importer/cmdname.nim", # (constants only)
  ]
  withState = [
    "src/nimchoo/packages/util/profiling/profiling.nim", # (the timings, by phase)
    "src/nimchoo/packages/db/checkpointer.nim", # (the stop flag, an atomic)
    "src/nimchoo/packages/importer/pool.nim",
      # (the channels of the workers: Nim's `Channel` must be global)
    "src/nimchoo/packages/db/access.nim",
      # (the authorizer's thread variables, which SQLite's callback reads)
  ]

suite "the rules every module keeps":
  test "it opens with its documentation, a `##` comment":
    for s in sources("src"):
      if s.path notin generated:
        checkpoint s.path
        check s.text.startsWith("##")
  test "it pushes `raises: []`, so a proc raises only what it says (but the documented exceptions)":
    for s in sources("src"):
      if s.path notin generated and s.path notin withoutPush and
          not s.path.endsWith("/package.nim"):
        checkpoint s.path
        check "{.push raises: [].}" in s.text
  test "no mutable state of its own, but where the rules say":
    for s in sources("src"):
      if s.path notin withState:
        for line in s.text.splitLines:
          if line.startsWith("var ") or line == "var":
            checkpoint s.path & ": " & line
            check false
