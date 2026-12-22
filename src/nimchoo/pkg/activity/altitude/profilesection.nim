## The profile of a ride, as a section of the summary of an activity (`summary/sections`): its altitude (`blend`, the
## stretches of riding one after another) drawn in braille with what other packages mark on it (`marks.nim`: the climbs
## above, the segments below), as `drawing.nim` lays it out.  The headline is a sparkline and the range of heights;
## folded, that is all it shows.  Nothing for a ride without the heights of the ground (yet: `fill.nim`).

import std/options
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/units
import ../../spine/series/stored
import ../../spine/user/session
import ../../view/summary/[blocks, sections]
import ./[blend, drawing, marks, profile]

{.push raises: [].}

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let profiles = rideProfiles(st.db, ActivityId(id), readTrack(st.db, ActivityId(id)))
  if profiles.isNone:
    return @[]
  var elev, t: seq[float]
  for p in profiles.get:
    elev.add p.elev
    t.add p.t
  if elev.len < 2:
    return @[]
  var marked: seq[Mark]
  for m in ext.get(profileMarkPoint):
    marked.add m.read(st, ext, ActivityId(id))
  let s = sketch(elev, t, stepM, marked)
  if s.lines.len == 0:
    return @[]
  @[
    headline("profile", s.sparkline, lineOf(altitudes(s.lowest, s.highest))),
    drawing(s.lines),
  ]

proc contribution*(): Contribution =
  ## The profile of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "profile",
      tables: @["activity", "ride_break", "series", "terrain"],
      summary: ~"the ride's altitude drawn to scale, coloured by gradient, its climbs above and segments below",
      read: read,
    ),
  )
