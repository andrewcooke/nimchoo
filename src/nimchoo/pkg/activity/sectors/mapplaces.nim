## The climbs and segments that are selected and that the rides on the map were on (`map/lines`, `lnPlaces`): their
## gates, and each effort, between the times it crossed them, so that the page can draw them, compare the attempts on
## one, and mark it on the plots.

import std/[options, tables]
import ../../../core/[errors, extension, line]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../view/map/lines
import ./[chosen, kinds, match, routes]

{.push raises: [].}

proc gatesOf(st: Session, sector: int64): seq[GateLine] {.raises: [StoreError].} =
  ## The start and the finish of the sector (the lines `overPaths` counts a pass across); none if it has no length.
  let g = gateLines(readRoute(st, sector))
  if g.isSome:
    result = @[g.get.start, g.get.finish]

proc places(
    st: Session, things: seq[int64]
): seq[Place] {.nimcall, raises: [StoreError].} =
  ## What is selected that the rides have efforts on, in the order of each kind's selection, one kind after another.
  for kind in st.extensions.get(sectorKindPoint):
    let chosen = chosenOf(st, kind)
    var names: Table[int64, string]
    for d in kind.describe(st, chosen):
      names[d.id] = d.cells[0].plainText
    for e in st.db.query(
      tuple[sector, activity: int64, start, finish: float],
      """select e.sector_id, e.activity_id, e.start_epoch, e.finish_epoch
          from json_each(:sectors) s cross join effort e on e.sector_id = s.value
          where e.activity_id in (select value from json_each(:things))
          order by s.key, e.activity_id, e.start_epoch""",
      sectors = jsonList(chosen),
      things = jsonList(things),
    ):
      if result.len == 0 or result[^1].id != e.sector:
        result.add Place(
          id: e.sector,
          kind: kind.name,
          name: names.getOrDefault(e.sector),
          gates: gatesOf(st, e.sector),
        )
      result[^1].stretches.add Stretch(
        thing: e.activity, start: e.start, finish: e.finish
      )

proc contributions*(): seq[Contribution] =
  ## The places, offered to the map.
  @[
    contribute(
      mapLinePoint,
      MapLine(
        tables: @["activity", "effort", "sector", "sector_selection"],
        name: placesName,
        kind: lnPlaces,
        places: places,
      ),
    )
  ]
