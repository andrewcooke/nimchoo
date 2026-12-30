## Where the rides on the map were on the climbs and segments that are selected (`map/lines`, `lnStretches`): each
## effort, between the times it crossed the gates, so that the page can compare the attempts on one, and mark it on the
## plots.

import std/[options, tables]
import ../../../core/[errors, extension, line]
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../../view/map/lines
import ./[chosen, kinds]

{.push raises: [].}

proc stretches(
    st: Session, things: seq[int64]
): seq[Stretch] {.nimcall, raises: [StoreError].} =
  ## The efforts of the rides on what is selected, in the order of each kind's selection, one kind after another.
  var ids: seq[int64]
  var known: Table[int64, tuple[kind, name: string]]
  for kind in st.extensions.get(sectorKindPoint):
    let chosen = chosenOf(st, kind)
    ids.add chosen
    for d in kind.describe(st, chosen):
      known[d.id] = (kind.name, d.cells[0].plainText)
  for e in st.db.query(
    tuple[sector, activity: int64, start, finish: float],
    """select e.sector_id, e.activity_id, e.start_epoch, e.finish_epoch
        from json_each(:sectors) s cross join effort e on e.sector_id = s.value
        where e.activity_id in (select value from json_each(:things))
        order by s.key, e.activity_id, e.start_epoch""",
    sectors = jsonList(ids),
    things = jsonList(things),
  ):
    result.add Stretch(
      thing: e.activity,
      place: e.sector,
      kind: known.getOrDefault(e.sector).kind,
      name: known.getOrDefault(e.sector).name,
      start: e.start,
      finish: e.finish,
    )

proc contributions*(): seq[Contribution] =
  ## The efforts, offered to the plots of the map of the activities.
  @[
    contribute(
      mapLinePoint,
      MapLine(
        subject: "activities",
        tables: @["activity", "effort", "sector", "sector_selection"],
        name: stretchesName,
        kind: lnStretches,
        stretches: stretches,
      ),
    )
  ]
