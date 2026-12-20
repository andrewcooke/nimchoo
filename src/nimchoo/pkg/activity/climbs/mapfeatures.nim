## The climbs as GeoJSON features for the map's frames (`mapframes.nim`; their gates and efforts are `sectors`').  Every
## feature says what it is in a property `kind` ("climb") and carries only facts, never colours or widths: the frame's
## drawing decides how things look.  Pure.

import std/[json, options, strutils]
import ../../library/ui/[quantity, units]

{.push raises: [].}

type Climb* = object
  id*: int64
  name*: string ## as shown: "Farellones₃"
  category*: Option[string] ## none if it has none
  lengthM*, gainM*, gradient*: float
  geometry*: string ## GeoJSON text of the climb's line (with heights)

func facts(c: Climb): string =
  ## What the popup says under the name: "category 2, 3.2km, +250m, 7.1%".
  (if c.category.isSome: "category " & c.category.get & ", " else: "") & $km(c.lengthM) &
    ", " & $climbed(c.gainM) & ", " & $written(quGradient, c.gradient)

proc climbFeature*(c: Climb): string =
  ## One feature, on one line.  Properties: kind ("climb"), id, name, category (if it has one), length_m, gain_m, gradient
  ## (percent), facts (what the popup says under the name).
  var props = "\"kind\":\"climb\",\"id\":" & $c.id & ",\"name\":" & escapeJson(c.name)
  if c.category.isSome:
    props.add ",\"category\":" & escapeJson(c.category.get)
  props.add ",\"length_m\":" & $int(c.lengthM + 0.5) & ",\"gain_m\":" &
    $int(c.gainM + 0.5) & ",\"gradient\":" & formatFloat(c.gradient, ffDecimal, 1) &
    ",\"facts\":" & escapeJson(c.facts)
  "{\"type\":\"Feature\",\"properties\":{" & props & "},\"geometry\":" & c.geometry & "}"
