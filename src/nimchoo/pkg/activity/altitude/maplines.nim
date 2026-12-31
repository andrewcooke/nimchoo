## The altitude of an activity and its gradient, offered to the plots of the map (`map/values`): the ride's altitude
## (`blend`: the device's and the terrain's blended), in its stretches of riding.

import std/options
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/readings/readings
import ../../library/time/time
import ../../spine/series/stored
import ../../spine/user/session
import ../../view/map/lines
import ./[blend, profile]

{.push raises: [].}

func profileValue(
    name, title, unit: string,
    about: Line,
    values: proc(p: Profile): seq[float] {.closure, noSideEffect, raises: [].},
): MapValue =
  ## Values of the ride's profile, at its steps; none in the gaps between its stretches.
  MapValue(
    tables: @["activity", "ride_break", "series", "terrain"],
    name: name,
    title: title,
    summary: about,
    unit: unit,
    make: proc(st: Session, thing: int64): seq[Sample] {.raises: [StoreError].} =
      let id = ActivityId(thing)
      for p in rideProfiles(st.db, id, readTrack(st.db, id)).get(@[]):
        for i, v in values(p):
          result.add (UnixTime(p.t[i]), v)
    ,
  )

func gradientOver(
    lengthM: float
): proc(p: Profile): seq[float] {.closure, noSideEffect, raises: [].} =
  result =
    func (p: Profile): seq[float] =
      p.gradients(lengthM)

proc contributions*(): seq[Contribution] =
  ## The altitude and the gradients.
  @[
    contribute(
      mapValuePoint,
      profileValue(
        "altitude",
        "altitude",
        "m",
        ~"the altitude of each activity: the device's and the terrain's blended",
        func (p: Profile): seq[float] =
          p.elev,
      ),
    ),
    contribute(
      mapValuePoint,
      profileValue(
        "gradient100m",
        "gradient 100m",
        "%",
        ~"the gradient of each activity, over 100m of its altitude: the ramps",
        gradientOver(100.0),
      ),
    ),
    contribute(
      mapValuePoint,
      profileValue(
        "gradient500m",
        "gradient 500m",
        "%",
        ~"the gradient of each activity, over 500m of its altitude: the climbs",
        gradientOver(500.0),
      ),
    ),
  ]
