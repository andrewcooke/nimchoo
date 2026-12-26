## The rides ranked by their best time over a target, as the section of its summary (`summary/sections`): how many, and
## their medals, then a row each (`activities/rankedrides`), the fastest first, with its average speed over a distance.
## Each row is about the part of the ride that it was, which the map of the ride shows (`summary/insets`).

import std/times
import ../../../core/[errors, extension, line, markup]
import ../../library/ui/units
import ../../spine/user/session
import ../activities/rankedrides
import ../ranks/[places, ranks]
import ../../view/summary/[blocks, sections]
import ./[ranking, subject, targets]

{.push raises: [].}

proc readRides(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  ## The user's rides that reached the target `id`, the fastest first.  None: no ride did.
  let target = Target(id)
  let standings = standingsIn(st, bestTimes, target, st.userId, getTime())
  if standings.len == 0:
    return @[]
  func shown(elapsed: float): Line =
    target.timeShown(elapsed)

  @[
    headline("rides", plain(count(standings.len)), note(medals(standings))),
    rankedRides(st, standings, shown),
  ]

proc contribution*(): Contribution =
  ## The rides that reached a target, offered to the summary of the bests.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: bestsName,
      name: "rides",
      tables: @["activity", "file", "tagged", "best", "activity_selection"],
      summary: ~"your rides by their best time over the distance, or up a climb of the category, the fastest first, with their places and medals (the selected in colour)",
      read: readRides,
    ),
  )
