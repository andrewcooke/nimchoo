## The one way a test makes the `Globals` of a run on a database: offline (no test uses the network: CLAUDE.md), with the
## registry's fragments, access model and extensions.  A guard (`tests/core/test_rules.nim`) refuses a `Globals` with a
## database made any other way, so a new test cannot reach the network or the author's cache by leaving it out.

import std/options
import nimchoo/core/[extension, globals, logfile]
from nimchoo/registry import allAccess, allFragments, extensions

proc testGlobals*(
    db: string,
    user = "",
    log: Log = nil,
    readOnly = false,
    extensions: Extensions = registry.extensions,
): Globals =
  ## The globals of a run on the database `db` (as `user`, if given; with `log`, if given).
  Globals(
    dbPath: some(db),
    user: (if user.len > 0: some(user) else: none(string)),
    fragments: allFragments,
    access: allAccess,
    extensions: extensions,
    log: log,
    readOnly: readOnly,
    offline: true,
  )
