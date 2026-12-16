## The near copies among the climbs (`overlap.nearCopies`: two climbs nearly the same, as a ride that stops a little
## short of a climb's top makes a climb of its own): `--duplicates` finds them, `--distinct` marks pairs as not copies
## (`climb_distinct`), and a list of them shows each group of copies together.

import std/[algorithm, sequtils, sets]
import ../../../core/errors
import ../../library/groups/groups
import ../../resource/db/statement
import ../../spine/user/session
import ../sectors/overlap

{.push raises: [].}

proc copyPairs*(st: Session): seq[tuple[a, b: int64]] {.raises: [StoreError].} =
  ## The pairs of climbs that are near copies (`overlap.nearCopies`), but those marked as not duplicates (`--distinct`).
  let marked =
    st.db.query(tuple[a, b: int64], "select lo_id, hi_id from climb_distinct").toHashSet
  for p in nearCopies(st):
    if p notin marked:
      result.add p

proc duplicateClimbs*(st: Session, retired: bool): seq[int64] {.raises: [StoreError].} =
  ## The climbs that are near copies of another (`copyPairs`), among the retired climbs or among the others:
  ## retiring one of two near copies leaves the other a duplicate of nothing.
  let state = st.db.query(
    int64, "select id from sector where retired = :retired", retired = ord(retired)
  ).toHashSet
  var found = initHashSet[int64]()
  for (a, b) in copyPairs(st):
    if a in state and b in state:
      found.incl a
      found.incl b
  found.toSeq.sorted

proc groupedByCopies*(
    st: Session, ids: seq[int64]
): seq[seq[int64]] {.raises: [StoreError].} =
  ## The climbs `ids` in groups of near copies (a climb that is a near copy of one of a group joins it,
  ## `groups.groupsOf`): the groups in the order of their first climb, each in the order of `ids`.
  groupsOf(ids, copyPairs(st))
