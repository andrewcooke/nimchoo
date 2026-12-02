## Imported first by tests/all.nim (and by shims.nim): the tests use a cache directory and a log of their own, never the
## author's, and a test program answers `--inflate` as `nch` does.
## A test that points NCH_CACHE somewhere else puts it back with `useTestCache()` (never unsets it,
## which would send later tests to the author's cache).
{.used.} # (imported for what it does when loaded)

import std/os
import nimchoo/packages/util/zip/zipchild

proc useTestCache*() =
  putEnv("NCH_CACHE", getTempDir() / "nch-test-cache")

useTestCache()
delEnv("NCH_USER") # (the author's choice of user is not the tests')
putEnv("NCH_LOG", getTempDir() / "nch-test-log" / "nch.log")
  # (a command run as `nch` runs is logged here)

# A test program that runs a command (`nch import`) gets the downloads' real environment, whose inflater runs this very
# program again with `--inflate` (download/fetch.realEnv): answer it as `nch` does, before any test runs.

let params = commandLineParams()
if params.len > 0 and params[0] == inflateFlag:
  quit(inflateChildMain(params[1 ..^ 1]))
