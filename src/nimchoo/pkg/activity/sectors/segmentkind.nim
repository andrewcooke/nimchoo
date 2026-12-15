## The sectors as a kind of segment (`segments/kinds`): a sector is described by its name and length, the longest first.

import std/tables
import ../../../core/[errors, extension]
import ../../library/ui/units
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../segments/[display, kinds, shown]

{.push raises: [].}

const sectorHeadings = @["sector", "length"] ## the headings of a sector's cells

proc describeSectors(
    st: Session, ids: seq[int64]
): seq[Described] {.nimcall, raises: [StoreError].} =
  let names = shownNames(st)
  for r in st.db.query(
    tuple[id: int64, lengthM: float],
    """select s.id, s.length_m from segment s join sector c on c.segment_id = s.id
        where s.id in (select value from json_each(:ids)) order by s.length_m desc, s.id""",
    ids = jsonList(ids),
  ):
    result.add Described(
      id: r.id, cells: @[names.getOrDefault(r.id, notYetNamed), km(r.lengthM)]
    )

proc contribution*(): Contribution =
  ## The sectors, a kind of segment.
  contribute(
    segmentKindPoint,
    SegmentKind(
      name: "sectors",
      one: "sector",
      tables: @["sector", "segment", "segment_name_number"],
      headings: sectorHeadings,
      describe: describeSectors,
    ),
  )
