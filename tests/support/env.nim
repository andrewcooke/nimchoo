## Imported first by tests/all.nim (and by shims.nim): the tests use a cache directory, a database and a log of their
## own, never the author's, and a test program answers `--inflate` as `nch` does.  A test that points NCH_CACHE
## somewhere else puts it back with `useTestCache()` (never unsets it, which would send later tests to the author's
## cache).
{.used.} # (imported for what it does when loaded)

import std/os
import nimchoo/pkg/library/zip/zipchild

proc useTestCache*() =
  putEnv("NCH_CACHE", getTempDir() / "nch-test-cache")

template withoutCache*(body: untyped) =
  ## `body` with no cache directory to be had (as under some cron jobs), then the test cache again.
  var kept: seq[(string, string)]
  for v in ["NCH_CACHE", "XDG_CACHE_HOME", "HOME"]:
    if existsEnv(v):
      kept.add (v, getEnv(v))
      delEnv(v)
  try:
    body
  finally:
    for (v, value) in kept:
      putEnv(v, value)
    useTestCache()

useTestCache()
putEnv("NCH_DB", getTempDir() / "nch-test-none" / "nch.db")
  # (what a command that is given no database would use: there is none, nor an import running on it)
delEnv("NCH_USER") # (the author's choice of user is not the tests')
putEnv("NCH_LOG", getTempDir() / "nch-test-log" / "nch.log")
  # (a command run as `nch` runs is logged here)

# A test program that runs a command (`nch import`) gets the downloads' real environment, whose inflater runs this very
# program again with `--inflate` (download/fetch.realEnv): answer it as `nch` does, before any test runs.

let params = commandLineParams()
if params.len > 0 and params[0] == inflateFlag:
  quit(inflateChildMain(params[1 ..^ 1]))
