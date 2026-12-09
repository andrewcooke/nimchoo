## The gates of segments and the efforts on them, as GeoJSON features for the map's frames (`mapframes.nim`).  Every feature
## says what it is in a property `kind` ("gate", "effort"), and the kind of its segment in `segment` and `segments` (one
## and many: "climb", "climbs"); it carries only facts, never colours or widths: the frame's drawing decides how things
## look.  Pure.

import std/[json, math, strutils]
import ../../../core/ids
import ../../library/time/time
import ../../library/ui/[interval, units]

{.push raises: [].}

type
  Kinded* = object ## a segment, named as shown, with its kind's names
    id*: int64
    name*: string ## as shown: "Farellones₃"
    one*, many*: string ## the kind's names: "climb", "climbs"

  GateLine* = object ## one gate of a segment, drawn as a short line across the road
    segment*: Kinded
    start*: bool ## the start gate; else the finish gate
    ends*: array[2, tuple[lon, lat: float]]

  EffortLine* = object
    ## the part of a ride that is an effort on a segment: its positions between the stored start and finish times
    activityId*: ActivityId
    segment*: Kinded
    startT*, finishT*: float ## Unix seconds, interpolated at the gates
    elapsedS*, startM*: float
    points*: seq[tuple[lon, lat: float]]

func pt(p: tuple[lon, lat: float]): string =
  "[" & formatFloat(p.lon, ffDecimal, 6) & "," & formatFloat(p.lat, ffDecimal, 6) & "]"

func segmentProps(s: Kinded): string =
  ",\"id\":" & $s.id & ",\"name\":" & escapeJson(s.name) & ",\"segment\":" &
    escapeJson(s.one) & ",\"segments\":" & escapeJson(s.many)

proc gateFeature*(g: GateLine): string =
  ## One feature, on one line: a gate as a LineString.  Properties: kind ("gate"), the segment's (id, name, segment,
  ## segments), end ("start" or "finish").
  "{\"type\":\"Feature\",\"properties\":{\"kind\":\"gate\"" & segmentProps(g.segment) &
    ",\"end\":" & escapeJson(if g.start: "start" else: "finish") &
    "},\"geometry\":{\"type\":\"LineString\",\"coordinates\":[" & pt(g.ends[0]) & "," &
    pt(g.ends[1]) & "]}}"

proc effortFeature*(e: EffortLine): string =
  ## One feature, on one line: the part of the ride as a LineString.  Properties: kind ("effort"), activity, the
  ## segment's (id, name, segment, segments), start and finish (UTC, ISO 8601), elapsed (as every interval is written,
  ## `22m05s`) and started (how far along the ride the start gate was crossed, as every distance is written, `3.2km`):
  ## the drawing shows them as they are.
  var coords: seq[string]
  for p in e.points:
    coords.add pt(p)
  "{\"type\":\"Feature\",\"properties\":{\"kind\":\"effort\",\"activity\":" &
    $e.activityId & segmentProps(e.segment) & ",\"start\":" &
    escapeJson(isoUtc(UnixTime(int64(round(e.startT))))) & ",\"finish\":" &
    escapeJson(isoUtc(UnixTime(int64(round(e.finishT))))) & ",\"elapsed\":" &
    escapeJson(exactInterval(e.elapsedS)) & ",\"started\":" & escapeJson(km(e.startM)) &
    "},\"geometry\":{\"type\":\"LineString\",\"coordinates\":[" & coords.join(",") &
    "]}}"
