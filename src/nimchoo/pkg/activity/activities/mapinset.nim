## The small map of a ride, over its page (`summary/insets`): all of its route, over the roads that you have ridden
## there and the names of places; the part that the cursor's row is about (an effort on a climb, a best time, a
## heart-rate zone: `about.About`, Unix seconds) bright and the rest not.

import std/[options, sequtils, tables]
import ../../../core/[errors, extension, ids, markup]
import ../../library/ride/coord
import ../../library/time/time
import ../../library/ui/[inset, laidout]
import ../../spine/series/stored
import ../../spine/user/session
import ../smallmap/[drawing, offered, reading]
import ../../view/summary/sections

{.push raises: [].}

const times = 1.1 ## the map is so many times as large as the route

func wayOf(coords: seq[Coord]): Way =
  coords.mapIt((lon: it.lon, lat: it.lat))

func timed(coords: seq[Coord]): Timed =
  coords.mapIt((at: (lon: it.lon, lat: it.lat), t: it.t.seconds))

func within(track: Track, e: Extent): seq[Way] =
  ## The parts of the ride in the extent, one for each stretch that has any.
  for stretch in track:
    let part = stretch.filterIt(it.t.seconds in e.start .. e.finish)
    if part.len > 0:
      result.add part.wayOf

proc draw(
    st: Session, id: int64, behind: Behind, wider: float, columns, rows: int
): Picture {.nimcall, raises: [StoreError].} =
  let track = readTrack(st.db, ActivityId(id))
  if track.len == 0:
    return saying(~"no positions in the file")
  let route = track.mapIt(it.wayOf)
  let area = areaRound(route, times * wider, columns, rows)
  let back =
    area.backdrop(st.namesIn(area), route, st.ridesIn(area, behind).values.toSeq)
  let whole = area.brightOf(route)
  result = proc(chosen: Option[About]): Pictured =
    let bright =
      if chosen.isNone:
        none(Bright)
      else:
        case chosen.get.kind
        of abStretch:
          area.partOf(track.within(chosen.get.extent))
        of abBand:
          some(area.bandOf(track.mapIt(it.timed), chosen.get))
    if bright.isSome:
      back.mapOf(bright.get, route)
    else:
      back.mapOf(whole)

proc contribution*(): Contribution =
  ## The small map of an activity, offered to its summary.
  contribute(
    summaryInsetPoint,
    mapInset("activities", @["activity", "file", "ride_break", "route", "series"], draw),
  )
