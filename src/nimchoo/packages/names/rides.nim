## What `nch landmarks` needs of the activities, which are above this package (they are named from it): the point of
## return of the selected ride (`return`, a word for a position), and naming again the rides near a new landmark
## (`--rename`).  This is an extension point of this package (`landmarkRidesPoint`), contributed by `activities`.

import ../../core/[errors, extension, globals, line]
import ../geo/position
import ../user/session

{.push raises: [].}

type
  ReturnKind* = enum
    rkFound
    rkNone

  Returned* = object
    ## the point of return of the user's selected ride, or why there is none
    case kind*: ReturnKind
    of rkFound:
      at*: Position
      ride*: string ## the ride, said the standard way (`importer/describe.activityLine`)
    of rkNone:
      why*: Line ## not one ride selected, no positions, never far from its start

  LandmarkRides* = object
    pointOfReturn*: proc(st: Session): Returned {.nimcall, raises: [StoreError].}
      ## where the user's one selected ride turned round (`names/activity.pointOfReturn`)
    renameNear*: proc(
      g: Globals, st: Session, at: Position, radiusM: float, who: string
    ): int {.nimcall, raises: [].}
      ## name again the user's rides whose route passes within `radiusM` of `at` (as `nch activities --rename`, and
      ## saying so); the exit status (a failure said as `who`, the command)

const landmarkRidesPoint* = extensionPoint(LandmarkRides, "names/rides")
  ## what `nch landmarks` needs of the activities

proc landmarkRides*(g: Globals): LandmarkRides =
  ## The one contribution (`activities`).
  let all = g.extensions.get(landmarkRidesPoint)
  doAssert all.len == 1, "one package gives landmarks the rides (activities)"
  all[0]
