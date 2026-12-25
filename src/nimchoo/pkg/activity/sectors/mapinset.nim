## The small map of a climb or a segment, over its page (`summary/insets`): its route, with room round it to say where it is,
## over the roads that you have ridden there, and the names of places.

import std/[options, sequtils]
import ../../../core/errors
import ../../library/ui/laidout
import ../../spine/user/session
import ../smallmap/[drawing, offered, reading]
import ../../view/summary/sections
import ./[kinds, match, routes]

{.push raises: [].}

const times = 3.0
  ## the map is so many times as large as the sector: one alone could be anywhere

proc draw(
    st: Session, id: int64, columns, rows: int
): Picture {.nimcall, raises: [StoreError].} =
  let path = readRoute(st, id)
  let route: seq[Way] =
    @[toSeq(0 ..< path.len).mapIt((lon: path.lon[it], lat: path.lat[it]))]
  let area = areaRound(route, times, columns, rows)
  let drawn = area.mapOf(
    route, st.namesIn(area), some(st.riddenIn(area)), homes = st.homesFor, ended = true
  )
  result = proc(chosen: Option[Extent]): Pictured =
    drawn

func sectorMapInset*(k: SectorKind): SummaryInset =
  ## The small map of a sector of the kind, offered to the summary of the kind's subject.
  mapInset(k.name, @["activity", "file", "route", "sector"], draw)
