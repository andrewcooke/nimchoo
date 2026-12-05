## Naming activities again (`nch activities --rename`, and `nch landmarks --rename` for the rides near a new landmark):
## their names forgotten and made as an import makes them, from the places and the landmarks as they are now.

import std/options
import ../../core/[errors, globals, ids, line, markup]
import ../cache/cache
import ../importer/naming
import ../names/open
import ../ui/units
import ../user/session
import ./cmdname

{.push raises: [].}

proc renameActivities*(
    g: Globals, st: Session, ids: seq[ActivityId], who = "nch " & commandName
): int {.raises: [].} =
  ## Forget the names of the activities and make them again, saying how many; the exit status (a failure said as `who`).
  let names = openNames(
    g,
    st,
    commandName,
    proc(line: Line) {.closure, raises: [].} =
      g.show(osErr, line),
  )
  if names.isNone:
    return failure(g, who, noCacheDir)
  try:
    st.forgetNames(ids)
    let n = ensureActivityNames(st, names.get)
    g.done(
      ~"named {counted(n.total, \"activity\", \"activities\")} again: {n.detailText}"
    )
    exitOk
  except StoreError, DownloadError:
    failure(
      g,
      who,
      ~"{getCurrentExceptionMsg()} (the names not made are made by the next `nch import`)",
    )
