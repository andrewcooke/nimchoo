## What other packages do with the activities an import has just made: an extension point of this package, for what
## needs their ids and would be wrong done again later (`selection` makes them the selection, `climbs` their climbs the
## climbs selection, `segments` their segments the segments selection; what is worked out from the activities is
## `upkeep/tasks`, run before).  The importer calls each contribution once after every import, when the files are
## committed and what is kept has been brought up to date, with the activities that are new (this user's, in the order
## of their ids: none if the import added none, and then each leaves its selection alone) and a context (the settings of
## the run, and how to be seen), and says what it reports, a line each.  One that fails does not undo the import: a
## failure says what was not done, and the import's exit status is 1.  The contributions run in dependency order, each
## as `upkeep/step.runStep` runs a step.

import ../../../core/[errors, extension, ids]
import ../user/session
import ../../registry/upkeep/step

{.push raises: [].}

type AfterImport* = object
  run*: proc(st: Session, ids: seq[ActivityId], ctx: StepContext): seq[StepReport] {.
    nimcall, raises: [StoreError, DownloadError]
  .}
    ## do it, showing how far it has got; what it has to say, a line each (none: nothing)
  failed*: string ## said when it raised: "the new activities could not be selected"

const afterImportPoint* = extensionPoint(AfterImport, "importer/after")
  ## What is done after an import (dev/PACKAGES.md, "Extension points").
