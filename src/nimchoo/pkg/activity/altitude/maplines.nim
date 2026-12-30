## The altitude of an activity and its gradient, offered to the plots of the map (`map/lines`): the ride's altitude
## (`blend`: the device's and the terrain's blended), in its stretches of riding.

import std/options
import ../../../core/[errors, extension, ids, line, markup]
import ../../spine/series/stored
import ../../spine/user/session
import ../../view/map/lines
import ./[blend, profile]

{.push raises: [].}

proc altitudeLine(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  ## The ride's altitude, a break between its stretches.
  let stretches = rideAltitude(st.db, ActivityId(thing))
  if stretches.isSome:
    for stretch in stretches.get:
      for (t, v) in stretch:
        result.add (int64(t), v)

proc gradientPoints(
    st: Session, id: ActivityId, lengthM: float
): seq[LinePoint] {.raises: [StoreError].} =
  ## The gradient of the ride's altitude, over a length.
  let profiles = rideProfiles(st.db, id, readTrack(st.db, id))
  if profiles.isSome:
    for p in profiles.get:
      for i, g in p.gradients(lengthM):
        result.add (int64(p.t[i]), g)

template gradientMaker(overM: static float): MakeLine =
  # (a template, as a {.nimcall.} proc cannot hold the length)
  proc(st: Session, thing: int64): seq[LinePoint] {.nimcall, raises: [StoreError].} =
    gradientPoints(st, ActivityId(thing), overM)

func gradientLine(name, title: string, about: Line, make: MakeLine): MapLine =
  MapLine(
    kind: lnValue,
    name: name,
    title: title,
    summary: about,
    unit: "%",
    tables: @["activity", "ride_break", "series", "terrain"],
    make: make,
  )

proc contributions*(): seq[Contribution] =
  ## The altitude and the gradients.
  @[
    contribute(
      mapLinePoint,
      MapLine(
        kind: lnValue,
        name: "altitude",
        title: "altitude",
        summary:
          ~"the altitude of each activity: the device's and the terrain's blended",
        unit: "m",
        tables: @["activity", "ride_break", "series", "terrain"],
        make: altitudeLine,
      ),
    ),
    contribute(
      mapLinePoint,
      gradientLine(
        "gradient100m",
        "gradient 100m",
        ~"the gradient of each activity, over 100m of its altitude: the ramps",
        gradientMaker(100.0),
      ),
    ),
    contribute(
      mapLinePoint,
      gradientLine(
        "gradient500m",
        "gradient 500m",
        ~"the gradient of each activity, over 500m of its altitude: the climbs",
        gradientMaker(500.0),
      ),
    ),
  ]
