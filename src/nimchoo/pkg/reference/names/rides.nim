## What `nch landmarks` needs of the activities, which are above this package (they are named from it): the point of
## return of the selected ride (`return`, a word for a position).  This is an extension point of this package
## (`landmarkRidesPoint`), contributed by `activities`; every package that knows of rides may contribute, and their
## answers are joined (`combined`).

import ../../../core/[errors, extension, globals, line, markup]
import ../../library/geo/position
import ../../spine/user/session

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

const landmarkRidesPoint* = extensionPoint(LandmarkRides, "names/rides")
  ## what `nch landmarks` needs of the activities

func combined*(answers: seq[Returned]): Returned =
  ## The answers of every contributor as one, which must be one ride: the one ride found; with more than one found, none
  ## (as with more than one selected); with none found, the first contributor's reason.
  var found: seq[Returned]
  for a in answers:
    if a.kind == rkFound:
      found.add a
  if found.len == 1:
    return found[0]
  if found.len > 1:
    return Returned(
      kind: rkNone, why: ~"`return` needs one selected ride, and {found.len} were found"
    )
  if answers.len > 0:
    return answers[0]
  Returned(kind: rkNone, why: ~"`return` needs one selected ride, and there is none")

proc selectedReturn*(g: Globals, st: Session): Returned {.raises: [StoreError].} =
  ## Where the user's one selected ride turned round, from every package that knows of rides (`combined`).
  var answers: seq[Returned]
  for r in g.extensions.get(landmarkRidesPoint):
    answers.add r.pointOfReturn(st)
  combined(answers)
