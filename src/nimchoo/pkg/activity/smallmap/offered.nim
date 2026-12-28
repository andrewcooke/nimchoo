## The key that shows a small map over the page of a thing, the same for every subject that has one: the package that
## manages the subject says how its map is drawn.

import ../../../core/errors
import ../../library/ui/laidout
import ../../spine/user/session
import ../../view/summary/sections

{.push raises: [].}

type DrawMap* = proc(
  st: Session, id: int64, behind: Behind, wider: float, columns, rows: int
): Picture {.nimcall, raises: [StoreError].}

func mapInset*(subject: string, tables: seq[string], draw: DrawMap): SummaryInset =
  ## The small map of a thing of the subject, for its page (`summary/insets`); `tables`, what it reads besides the
  ## places (`feature`).
  SummaryInset(
    subject: subject,
    name: "map",
    key: 'm',
    does: "a small map",
    tables: tables & "feature",
    context: "activities",
    draw: draw,
  )
