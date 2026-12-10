## Whether what a frame read (`startRecording`) is in the tables it declares.  SQLite tells of a `count(*)` through a view
## as a read of the table under it (core/ownership.nim), so a view declared covers the tables it reads.

import std/tables
import nimchoo/core/ownership
from nimchoo/registry import allFragments

let views = viewTables(allFragments)

func undeclared*(read, declared: seq[string]): seq[string] =
  ## The tables of `read` that `declared` does not name, nor a view it names reads.
  {.cast(noSideEffect).}:
    for t in read:
      var covered = t in declared
      for v in declared:
        if t in views.getOrDefault(v):
          covered = true
      if not covered:
        result.add t
