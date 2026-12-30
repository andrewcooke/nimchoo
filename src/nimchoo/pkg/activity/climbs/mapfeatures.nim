## The climbs as GeoJSON features for the map's frames (`mapframes.nim`).  Every
## feature says what it is in a property `kind` ("climb") and carries only facts, never colours or widths: the frame's
## drawing decides how things look.  Pure.

import std/[json, strutils]
import ../../../core/line
import ../../library/ui/[quantity, units]
import ../altitude/rules
import ../sectors/mapfeatures
import ../../view/map/lines

{.push raises: [].}

type Climb* = object
  id*: int64
  name*: string ## as shown: "Farellones₃"
  lengthM*, gainM*, gradient*: float
  gates*: seq[GateLine] ## its start and its finish
  geometry*: string ## GeoJSON text of the climb's line (with heights)

func facts(c: Climb): string =
  ## What the popup says under the name: "3.2km, +350m·2C, 7.1%".
  $km(c.lengthM) & ", " & climbedAs(c.gainM).plainText & ", " &
    $written(quGradient, c.gradient)

proc climbFeature*(c: Climb): string =
  ## One feature, on one line.  Properties: kind ("climb"), id, name, length_m, gain_m, gradient
  ## (percent), facts (what the popup says under the name), gates (`gatesProperty`).
  var props = "\"kind\":\"climb\",\"id\":" & $c.id & ",\"name\":" & escapeJson(c.name)
  props.add ",\"length_m\":" & $int(c.lengthM + 0.5) & ",\"gain_m\":" &
    $int(c.gainM + 0.5) & ",\"gradient\":" & formatFloat(c.gradient, ffDecimal, 1) &
    ",\"facts\":" & escapeJson(c.facts) & gatesProperty(c.gates)
  "{\"type\":\"Feature\",\"properties\":{" & props & "},\"geometry\":" & c.geometry & "}"
