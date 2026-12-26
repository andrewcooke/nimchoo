## What a landmark made or deleted changes: the names made from the landmarks (a ride that turns round in one, a climb
## that tops out in one).  An extension point of this package (`landmarkChangePoint`): each package that names things
## from the landmarks forgets the names in the circle, and says the task of `upkeep/tasks` that makes them again.
## `names` gives the rides' (`kept.nim`), `climbs` the climbs'; `nch landmarks` runs the tasks once the landmark is
## changed.

import std/sequtils
import ../../../core/[errors, extension]
import ../../resource/db/store

{.push raises: [].}

type LandmarkChange* = object
  forget*: proc(st: Store, lon, lat, radiusM: float) {.nimcall, raises: [StoreError].}
    ## forget the names made from what is in the circle (null: not named yet), every user's
  task*: string ## the task of `upkeep/tasks` that makes them again: "ride-names"

const landmarkChangePoint* = extensionPoint(LandmarkChange, "names/landmarks")
  ## what a landmark made or deleted changes

proc forgetThrough*(
    changes: seq[LandmarkChange], st: Store, lon, lat, radiusM: float
) {.raises: [StoreError].} =
  ## Every package forgets the names made from what is in the circle.
  for c in changes:
    c.forget(st, lon, lat, radiusM)

func tasksOf*(changes: seq[LandmarkChange]): seq[string] =
  ## The tasks that make the names again.
  changes.mapIt(it.task).deduplicate
