## The small map of a ride, over its page (`summary/insets`): all of its route and the names of places, the part that the
## cursor's row is about (an effort on a climb, a best time: `laidout.Extent`, Unix seconds) bright and the rest not.

import std/[options, sequtils]
import ../../../core/[errors, extension, ids, markup]
import ../../library/ride/coord
import ../../library/ui/[inset, laidout]
import ../../spine/series/stored
import ../../spine/user/session
import ../smallmap/[drawing, offered, reading]
import ../../view/summary/sections

{.push raises: [].}

const times = 1.1 ## the map is so many times as large as the route

func wayOf(coords: seq[Coord]): Way =
  coords.mapIt((lon: it.lon, lat: it.lat))

func within(track: Track, e: Extent): seq[Way] =
  ## The parts of the ride in the extent, one for each stretch that has any.
  for stretch in track:
    let part = stretch.filterIt(float(int64(it.t)) in e.start .. e.finish)
    if part.len > 0:
      result.add part.wayOf

proc draw(
    st: Session, id: int64, columns, rows: int
): Picture {.nimcall, raises: [StoreError].} =
  let track = readTrack(st.db, ActivityId(id))
  if track.len == 0:
    return saying(~"no positions in the file")
  let route = track.mapIt(it.wayOf)
  let area = areaRound(route, times, columns, rows)
  let (names, homes) = (st.namesIn(area), st.homesFor)
  result = proc(chosen: Option[Extent]): Pictured =
    let part =
      if chosen.isSome:
        track.within(chosen.get)
      else:
        @[]
    area.mapOf(route, names, part = part, homes = homes)

proc contribution*(): Contribution =
  ## The small map of an activity, offered to its summary.
  contribute(
    summaryInsetPoint,
    mapInset("activities", @["activity", "file", "ride_break", "series"], draw),
  )
