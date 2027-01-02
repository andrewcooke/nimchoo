## The models as a subject (`subject/subjects`), called `ff` in the views: the user's models selection.

import std/sequtils
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ./[curve, models]

{.push raises: [].}

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  load(st.db, st.userId, Model, selectedOnes()).mapIt(int64(it.id))

const modelsSubject = Subject(
  name: "ff",
  summary: ~"the models selection (see `nch ff --select`)",
  selected: selected,
  emptyHint: ~"see `nch ff --names NAME --select`",
)

proc contribution*(): Contribution =
  ## The models, offered to the subjects.
  contribute(subjectPoint, modelsSubject)
