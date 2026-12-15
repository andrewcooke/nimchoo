## The segments as a kind of sector (`sectors/kinds`): a segment is described by its name and length, the longest first.

import std/tables
import ../../../core/[errors, extension]
import ../../library/ui/units
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../sectors/[display, kinds, shown]

{.push raises: [].}

const segmentHeadings = @["segment", "length"] ## the headings of a segment's cells

proc describeSegments(
    st: Session, ids: seq[int64]
): seq[Described] {.nimcall, raises: [StoreError].} =
  let names = shownNames(st)
  for r in st.db.query(
    tuple[id: int64, lengthM: float],
    """select s.id, s.length_m from sector s join segment c on c.sector_id = s.id
        where s.id in (select value from json_each(:ids)) order by s.length_m desc, s.id""",
    ids = jsonList(ids),
  ):
    result.add Described(
      id: r.id, cells: @[names.getOrDefault(r.id, notYetNamed), km(r.lengthM)]
    )

proc contribution*(): Contribution =
  ## The segments, a kind of sector.
  contribute(
    sectorKindPoint,
    SectorKind(
      name: "segments",
      one: "segment",
      tables: @["segment", "sector", "sector_name_number"],
      headings: segmentHeadings,
      describe: describeSegments,
    ),
  )
