## Tests of what another thread or process does in its own time, written so that a slow machine (a loaded one: the tests
## run in parallel shards) makes them slower, never wrong.  Two ways, one for each kind of question:
##
## * **that things happen at the same time** is proved by the order of events, not by a stopwatch: `barrier` is a script
##   that waits until all its partners have started, so run one after another the first would wait for ever (and hit its
##   time limit), and run together they all go on (decided 2026-11-30, after "three runs of 0.5 s take under 1.3 s" failed
##   at 1.36 s under load);
## * **that a thread has done something by now** (a spinner has turned) is asked of a whole run, stopped before it is
##   read, and the run is made again with a longer wait until it has (`withLongerWaits`), as reading what a thread is still
##   writing is not safe.

import std/os

proc barrier*(dir, name: string, partners: int): string =
  ## A shell script for `/bin/sh -c` that marks `name` as started in `dir`, waits until `partners` have, then prints
  ## `name`.  `dir` must be empty to begin with, and is the partners' own.
  "touch '" & dir & "/" & name & "'; while [ $(ls '" & dir & "' | wc -l) -lt " &
    $partners & " ]; do sleep 0.01; done; echo " & name

proc freshDir*(path: string): string =
  ## An empty directory (made again if it was there).
  removeDir(path)
  createDir(path)
  path

proc withLongerWaits*(firstMs: int, run: proc(waitMs: int): bool, attempts = 8): bool =
  ## Whether `run` succeeds with a wait of `firstMs`, or twice that, three times ... (`attempts` in all).
  for k in 1 .. attempts:
    if run(firstMs * k):
      return true
  false
