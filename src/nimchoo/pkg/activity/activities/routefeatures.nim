## The routes of activities as GeoJSON features for `nch map --file` (`maproutes.nim`).  Every feature says what it is
## in a property `kind` ("route") and carries only facts, never colours or widths.  Pure: the geometry arrives as
## GeoJSON text from the database, the rest is put round it here.

import std/[json, options, strutils]
import ../../../core/ids
import ../../library/time/time

{.push raises: [].}

type Route* = object
  id*: ActivityId
  startT*: UnixTime
  sport*: string ## "" if unknown
  name*: string ## what the activity is called ("" if nothing: see `names`)
  distanceM*: Option[float]
  geometry*: string ## GeoJSON text of the route (a LineString or MultiLineString)

proc routeFeature*(r: Route): string =
  ## One feature, on one line.  Properties: kind ("route"), id, start (UTC, ISO 8601), name, sport, distance_m (the last
  ## three only if known).
  var props =
    "\"kind\":\"route\",\"id\":" & $r.id & ",\"start\":" & escapeJson(isoUtc(r.startT))
  if r.name.len > 0:
    props.add ",\"name\":" & escapeJson(r.name)
  if r.sport.len > 0:
    props.add ",\"sport\":" & escapeJson(r.sport)
  if r.distanceM.isSome:
    props.add ",\"distance_m\":" & formatFloat(r.distanceM.get, ffDecimal, 1)
  "{\"type\":\"Feature\",\"properties\":{" & props & "},\"geometry\":" & r.geometry & "}"

func featureCollection*(features: seq[string]): string =
  ## The whole file from its features (each a GeoJSON Feature, as text): valid JSON, a feature to a line, in the order
  ## given.
  "{\"type\":\"FeatureCollection\",\"features\":[\n" & features.join(",\n") & "\n]}\n"
