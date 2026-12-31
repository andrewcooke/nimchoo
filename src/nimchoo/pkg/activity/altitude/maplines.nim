## The altitude of an activity and its gradient, offered to the plots of the map (`map/lines`): the ride's altitude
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

proc profileLine(
    st: Session,
    thing: int64,
    values: proc(p: Profile): seq[float] {.noSideEffect, raises: [].},
): seq[Sample] {.raises: [StoreError].} =
  ## Values of the ride's profile, at its steps; none in the gaps between its stretches.
  let id = ActivityId(thing)
  let profiles = rideProfiles(st.db, id, readTrack(st.db, id))
  if profiles.isSome:
    for p in profiles.get:
      for i, v in values(p):
        result.add (UnixTime(p.t[i]), v)

proc altitudeLine(
    st: Session, thing: int64
): seq[Sample] {.nimcall, raises: [StoreError].} =
  profileLine(
    st,
    thing,
    func (p: Profile): seq[float] =
      p.elev,
  )

template gradientMaker(overM: static float): MakeLine =
  # (a template, as a {.nimcall.} proc cannot hold the length)
  proc(st: Session, thing: int64): seq[Sample] {.nimcall, raises: [StoreError].} =
    profileLine(
      st,
      thing,
      func (p: Profile): seq[float] =
        p.gradients(overM),
    )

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
