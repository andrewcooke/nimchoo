## Naming the activities that have no name, as a command shows it (the renaming of `nch activities --rename` and `nch
## landmarks --rename`; `nch import` shows it as its other steps after the files, `imported.nim`): on a terminal a line that turns a spinner while it goes on ("naming 37
## activities") and is left as what was done; elsewhere that line alone.  What was done, and the GPS errors, go to the log.

import std/options
import ../../../core/[errors, globals, logfile]
import ../../library/ui/units
import ../../resource/db/store
import ../../resource/download/fetch
import ../../spine/importer/named
import ./[countries, naming]

{.push raises: [].}

proc nameShown*(
    g: Globals, st: Store, names: Names, command: string
): Named {.raises: [StoreError, DownloadError].} =
  ## Name the activities that have no name (`naming.ensureActivityNames`), showing it; logged as `command`.
  let todo = pending(st).len
  if todo == 0:
    return
  let tell = names.dl.sink
  tell(
    DownloadEvent(
      kind: deWorking, label: "naming " & counted(todo, "activity", "activities")
    )
  )
  var told = false
  defer:
    if not told:
      tell(DownloadEvent(kind: deWorkDone)) # (it failed: the line goes)
  result = ensureActivityNames(st, names)
  told = true
  let named =
    "named " & counted(result.total, "activity", "activities") & ": " & result.detailText
  tell(DownloadEvent(kind: deWorkDone, said: some(named)))
  for e in result.gpsErrors:
    g.log.log(
      lvWarn,
      command,
      leAdvisory,
      e.where & "  " & counted(e.searches, "search", "searches") &
        " for a place not made: positions too far apart (GPS errors)",
    )
  g.log.log(lvInfo, command, leDone, named)
