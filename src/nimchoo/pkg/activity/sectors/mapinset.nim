## The small map of a climb or a segment, over its page (`summary/insets`): its route, with room round it to say where
## it is, over the roads that you have ridden there, and the names of places; and with the cursor on an effort, between
## them, the ride it was on: how it came there and where it went.  The roads are those of the rides that the page shows
## (`laidout.Behind`).

import std/[options, sequtils, tables]
import ../../../core/errors
import ../../library/ui/[about, laidout]
import ../../spine/user/session
import ../smallmap/[drawing, offered, reading]
import ../../view/summary/sections
import ./[kinds, match, ranks, routes]

{.push raises: [].}

const times = 3.0
  ## the map is so many times as large as the sector: one alone could be anywhere

proc draw(
    st: Session, id: int64, behind: Behind, wider: float, columns, rows: int
): Picture {.nimcall, raises: [StoreError].} =
  let path = readRoute(st, id)
  let route: seq[Way] =
    @[toSeq(0 ..< path.len).mapIt((lon: path.lon[it], lat: path.lat[it]))]
  let area = areaRound(route, times * wider, columns, rows)
  let rides = st.ridesIn(area, behind)
  let back = area.backdrop(st.namesIn(area), route, rides.values.toSeq)
  let sector = area.brightOf(route)
  let efforts = attemptsOn(st, @[id]).getOrDefault(id).mapIt(
      (
        row: stretch(int64(it.activityId), it.extent),
        ride: rides.getOrDefault(it.activityId),
      )
    )
  result = proc(chosen: Option[About]): Pictured =
    let on = efforts.filterIt(chosen == some(it.row))
    back.mapOf(sector, (if on.len > 0: on[0].ride else: @[]))

func sectorMapInset*(k: SectorKind): SummaryInset =
  ## The small map of a sector of the kind, offered to the summary of the kind's subject.
  mapInset(
    k.name,
    @["activity", "activity_selection", "effort", "file", "route", "sector", "tagged"],
    draw,
  )
