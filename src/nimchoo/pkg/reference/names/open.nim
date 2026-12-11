## The way into the names for a command: `openNames(g, st)` opens the downloads (`download/handle`: the cache,
## `--no-network`, the downloads told in the log and on the screen).  A command that wants a name needs to know nothing of
## caches, downloads or sinks.

import std/options
import ../../../core/[globals, line]
import ../../resource/db/store
import ../../resource/download/handle
import ./countries

{.push raises: [].}

proc openNames*(
    g: Globals,
    st: Store,
    command: string,
    say: proc(line: Line) {.closure, raises: [].},
): Option[Names] =
  ## The names for `st`, as `command` (the name the log uses).  None if there is no cache directory to keep them in.
  ## `say` is where the downloads are told on the screen (a line each).
  let dl = openDownloads(g, command, say)
  if dl.isNone:
    return none(Names)
  some(newNames(st, dl.get))
