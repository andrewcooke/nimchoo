## The climbs as a kind of sector (`sectors/kinds`): a climb is described the standard way (`describe`), the biggest
## first.

import std/[options, sets, tables]
import ../../../core/[errors, extension]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../sectors/[chosen, display, kinds, shown]
import ./[describe, report]

{.push raises: [].}

type ClimbRow =
  tuple[id: int64, lengthM, gainM, gradient: float, category: Option[string]]

proc describeClimbs(
    st: Session, ids: seq[int64]
): seq[Described] {.nimcall, raises: [StoreError].} =
  let names = shownNames(st)
  let picked = selectedIn(st, sqlOf("select sector_id from climb")).toHashSet
  for r in st.db.query(
    ClimbRow,
    """select s.id, s.length_m, c.gain_m, c.gradient_pct, c.category
         from sector s join climb c on c.sector_id = s.id
        where s.id in (select value from json_each(:ids)) order by c.gain_m desc, s.id""",
    ids = jsonList(ids),
  ):
    let climb = climbOf(
      names.getOrDefault(r.id, notYetNamed), r.category, r.lengthM, r.gainM, r.gradient
    )
    result.add Described(id: r.id, cells: climbCells(climb), selected: r.id in picked)

const climbKind* = SectorKind(
  name: "climbs",
  one: "climb",
  source: sqlOf("sector s join climb c on c.sector_id = s.id"),
  members: sqlOf("select sector_id from climb"),
  natural: @[("c.gain_m", true)],
  tables: @["climb", "sector_selection", "sector", "sector_name_number"],
  headings: climbHeadings,
  sortedBy: @[
    ("climb", "name"), ("length", "length"), ("gain", "gain"), ("gradient", "gradient")
  ],
    # (not `cat`: the category of a gain, which sorts climbs of one category no further)
  describe: describeClimbs,
  marks: msAbove,
) ## the climbs, a kind of sector

proc contribution*(): Contribution =
  ## The climbs, a kind of sector.
  contribute(sectorKindPoint, climbKind)
