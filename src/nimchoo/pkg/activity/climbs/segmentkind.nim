## The climbs as a kind of segment (`segments/kinds`): a climb is described the standard way (`describe`), the selected
## climbs first, then the biggest first.

import std/[algorithm, options, sets, tables]
import ../../../core/[errors, extension]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../segments/[display, kinds, shown]
import ./[chosen, describe, report]

{.push raises: [].}

type ClimbRow =
  tuple[id: int64, lengthM, gainM, gradient: float, category: Option[string]]

proc describeClimbs(
    st: Session, ids: seq[int64]
): seq[Described] {.nimcall, raises: [StoreError].} =
  let names = shownNames(st)
  let picked = chosenClimbs(st).toHashSet
  for r in st.db.query(
    ClimbRow,
    """select s.id, s.length_m, c.gain_m, c.gradient_pct, c.category
         from segment s join climb c on c.segment_id = s.id
        where s.id in (select value from json_each(:ids)) order by c.gain_m desc, s.id""",
    ids = jsonList(ids),
  ):
    let climb = climbOf(
      names.getOrDefault(r.id, unnamed), r.category, r.lengthM, r.gainM, r.gradient
    )
    result.add Described(
      id: r.id,
      cells: climbCells(climb),
      compact: compactClimbCells(climb),
      selected: r.id in picked,
    )
  result.sort(
    proc(a, b: Described): int =
      cmp(b.selected, a.selected)
  ) # (stable: the biggest first within each)

proc contribution*(): Contribution =
  ## The climbs, a kind of segment.
  contribute(
    segmentKindPoint,
    SegmentKind(
      name: "climbs",
      one: "climb",
      tables: @["climb", "climb_selection", "segment", "segment_name_number"],
      headings: climbHeadings,
      describe: describeClimbs,
    ),
  )
