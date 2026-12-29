## The altitude of an activity on a plot (`plot/frames`, for the subject `activity`) and, alone, on the plots of the map
## (`map/lines`): the ride's altitude (`blend`: the
## device's and the terrain's blended), in its stretches of riding, and with one ride the two it is made from, faint
## (`altitudeLines`), to see what the blend keeps and what it drops.

import std/options
import ../../../core/[errors, extension, ids, line, markup]
import ../../spine/series/stored as series
import ../../spine/user/session
import ../../view/map/lines
import ../../view/plot/frames
import ./[blend, profile, stored]

{.push raises: [].}

const
  terrainSeries = "terrain" ## the height of the ground under the ride, faint beside it
  altitudeLines = @[
    LineStyle(series: deviceSeries, opacity: recordedOpacity, alone: true),
    LineStyle(series: terrainSeries, opacity: 0.6, alone: true),
  ]
    ## the two the ride's altitude is made from, faint and with one ride only (to see what the
    ## blend keeps and what it drops); the device's the lighter, as what a device recorded always is

func flatPoints(stretches: seq[seq[Height]]): seq[Point] =
  for stretch in stretches:
    for (t, v) in stretch:
      result.add (int64(t), v)

proc makeAltitude(
    st: Session, id: ActivityId
): PlotData {.nimcall, raises: [StoreError].} =
  ## The ride's altitude and the two it is made from, as they are; nothing for a ride whose heights of the ground are
  ## not stored yet (never the device's alone: that would be a second altitude).
  let layers = rideLayers(st.db, id)
  if layers.isNone:
    return
  for (name, stretches) in [
    ("default", layers.get.ride),
    (deviceSeries, layers.get.device),
    (terrainSeries, layers.get.ground),
  ]:
    let points = flatPoints(stretches)
    if points.len > 0:
      result.series.add Series(name: name, points: points)

proc altitudeLine(
    st: Session, thing: int64
): seq[LinePoint] {.nimcall, raises: [StoreError].} =
  ## The ride's altitude, a break between its stretches.
  let layers = rideLayers(st.db, ActivityId(thing))
  if layers.isSome:
    result = flatPoints(layers.get.ride)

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
    subject: "activities",
    kind: lnValue,
    name: name,
    title: title,
    summary: about,
    unit: "%",
    tables: @["activity", "ride_break", "series", "terrain"],
    make: make,
  )

proc contributions*(): seq[Contribution] =
  ## The altitude, offered to the plot of an activity.
  @[
    contribute(
      plotFramePoint,
      PlotFrame(
        subject: "activity",
        name: "altitude",
        summary: ~"the altitude of the activity: the device's and the terrain's blended, and with one ride the two faint (none until the terrain is stored, at import or `nch climbs`)",
        shown: true,
        readsSelection: true,
        tables: @["activity", "ride_break", "series", "terrain"],
        unit: "m",
        mark: mkLine,
        lines: altitudeLines,
        axis: axActivity,
        makeActivity: makeAltitude,
      ),
    ),
    contribute(
      mapLinePoint,
      MapLine(
        subject: "activities",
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
