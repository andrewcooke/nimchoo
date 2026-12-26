## The bests as a subject (`subject/subjects`): the targets that the user's rides reached, for the summary to show one
## by one, each with the rides ranked by their best time over it (`ridesection.nim`).  They are fixed (`targets`), so
## there is no command to manage them; those selected are those that the selected activities reached, as the tags are.
## A target has no keys to sort by.

import std/[options, sequtils]
import ../../../core/[errors, extension, line, markup]
import ../../library/ui/units
import ../../resource/db/[sqltext, statement]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../registry/subject/subjects
import ./targets

{.push raises: [].}

const bestsName* = "bests" ## the subject's name

func thingId*(t: Target): int64 =
  ## The number of the target as a thing of the subject.
  int64(ord(t))

proc targetsOf(st: Session, which: Sql): seq[Pick] {.raises: [StoreError].} =
  ## The targets that the user's activities reached and that are `which` (SQL, of the target `b.target`), each with its
  ## best time and how many rides have one: "10km (12m51s@46.7kmh, 1,047 rides)".
  for (target, best, rides) in st.db.query(
    (Target, float, int),
    sqlOf(
      """select b.target, min(b.elapsed_s), count(*)
           from best b join activity a on a.id = b.activity_id join file f on f.id = a.file_id
          where f.user_id = :bestsUser and """
    )
      .with("bestsUser", st.userId) & which & " group by b.target order by b.target",
  ):
    let label =
      target.shown & plain(" (") & target.timeShown(best) &
      plain(", " & counted(rides, "ride", "rides") & ")")
    result.add Pick(id: target.thingId, start: none(int64), label: label.text)

proc selectedTargets(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The targets that the selected activities reached.
  targetsOf(
    st,
    sqlOf("b.target in (select target from best where activity_id in ") &
      selectedSql(st.userId) & ")",
  )

proc allTargets(st: Session): seq[Pick] {.nimcall, raises: [StoreError].} =
  ## The targets that any of the user's activities reached.
  targetsOf(st, sqlOf("1"))

proc selected(st: Session): seq[int64] {.raises: [StoreError].} =
  selectedTargets(st).mapIt(it.id)

const bestsSubject = Subject(
  name: bestsName,
  summary: ~"the distances and the categories of climb that the activities of the selection have a best time over",
  selected: selected,
  via: some("activity"),
  emptyHint: ~"see `nch activities --select`",
  pick: some(Picking(selection: selectedTargets, all: allTargets, sorts: none(Sorts))),
)

proc contribution*(): Contribution =
  ## The bests, offered to the subjects.
  contribute(subjectPoint, bestsSubject)
