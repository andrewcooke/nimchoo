## The models as a subject (`subject/subjects`), called `ff` in the views: the user's models selection, whose fitness,
## fatigue and form `nch plot ff` draws.

import std/sequtils
import ../../../core/[errors, extension, markup]
import ../../spine/user/session
import ../../registry/subject/subjects
import ./models

{.push raises: [].}

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  selectedModels(st.db, st.userId).mapIt(int64(it.id))

const modelsSubject = Subject(
  name: "ff",
  summary:
    ~"the fitness, fatigue and form of the models selection (see `nch ff --select`)",
  selected: selected,
  emptyHint: ~"see `nch ff CRITERIA --select`",
)

proc contribution*(): Contribution =
  ## The models, offered to the subjects.
  contribute(subjectPoint, modelsSubject)
