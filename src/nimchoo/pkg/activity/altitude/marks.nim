## What other packages mark on the profile of a ride (`profilesection.nim`): stretches of it, each a thin line along its
## length with a number at its end, above the profile (a climb) or below it (a segment), the number as the package shows
## it beside the thing (`markNumber`), so that one can be found from the other.  An extension point of this package
## (`profileMarkPoint`): the profile knows nothing of what is marked.

import ../../../core/[errors, extension, ids]
import ../../library/ui/units
import ../../spine/user/session

{.push raises: [].}

type
  MarkSide* = enum
    msAbove
      ## over the profile, as low as it goes without meeting it (a climb: over its top), the number a superscript
    msBelow ## under the distances, on the first row it fits, the number a subscript

  Mark* = object ## a stretch of a ride, marked
    side*: MarkSide
    startEpoch*, finishEpoch*: float
      ## when the ride reached its start and its end (Unix seconds)
    number*: int ## its number among the marks of its kind (from 1)

  ReadMarks* = proc(st: Session, ext: Extensions, id: ActivityId): seq[Mark] {.
    nimcall, raises: [StoreError]
  .} ## the marks of the activity `id` (none: nothing to mark)

  ProfileMarks* = object
    name*: string ## what is marked ("efforts")
    read*: ReadMarks

const profileMarkPoint* = extensionPoint(ProfileMarks, "altitude/marks")
  ## What is marked on the profile of a ride.

func markNumber*(side: MarkSide, n: int): string =
  ## The number of a mark as the profile and the package that gives it show it: "¹²" above, "₁₂" below.
  case side
  of msAbove:
    superscriptNumber(n)
  of msBelow:
    subscriptNumber(n)
