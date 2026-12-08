## What other packages do once an import has finished: an extension point of this package.  `names` names the activities
## that have no name, `selection` makes the new ones the selection.  The importer calls each contribution once after every
## import, when the files are committed and what is kept (`upkeep/tasks`: the terrain heights) has been brought up to date,
## with the activities that are new (this user's, in the order of their ids: none if the import added none, and each contribution decides what that means for it) and a context (the settings of the run,
## and how to be seen), and says what it reports, a line each.  One that fails does not undo the import: a failure says
## what was not done, and the import's exit status is 1.  The contributions run in dependency order,
## each as `upkeep/step.runStep` runs a step.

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
