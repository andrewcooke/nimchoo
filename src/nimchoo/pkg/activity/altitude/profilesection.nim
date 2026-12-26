## The profile of a ride, as a section of the summary of an activity (`summary/sections`): its altitude (`blend`, the
## stretches of riding one after another) drawn in braille as `drawing.nim` lays it out, a picture on which the window
## shows when the cursor's row happened (a best time, an effort on a climb, a heart-rate zone: `blocks.Piece.about`, Unix seconds).  The
## headline is the range of heights, the distance and the range of gradients; folded, that is all it shows.  Under it is a sparkline of the whole,
## with the cursor on which `←` and `→` move the profile (`laidout.Overview`).  Nothing for a ride without the heights
## of the ground (yet: `fill.nim`).

import std/options
import ../../../core/[errors, extension, ids, markup]
import ../../library/ui/[braille, laidout]
import ../../resource/db/statement
import ../../spine/series/stored
import ../../spine/user/session
import ../../view/summary/[blocks, sections]
import ./[blend, drawing, profile]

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
  let heights = elev.heights
  if elev.len < 2 or heights.isNone:
    return @[]
  let length = st.db
    .scalar(Option[float], "select distance_m from activity where id = :id", id = id)
    .get(stepM * float(elev.len - 1))
    # (the ride's, as its headline says, not the profile's own: they differ a little)
  let gradients = elev.gradientsOver(stepM, rideScale.along * float(cellDots.across))
    # (over a character of the drawing: what its colours show)
  let picture = proc(columns, rows: int, source: Option[Thing]): Picture =
    sketch(elev, t, stepM, columns, rows)
  @[
    headline("profile", @[], profileFigures(heights.get, length, gradients)),
    blocks.drawing(picture),
  ]

proc contribution*(): Contribution =
  ## The profile of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "profile",
      tables: @["activity", "ride_break", "series", "terrain"],
      summary: ~"the ride's altitude drawn to scale, coloured by gradient",
      read: read,
    ),
  )
