## The segments as GeoJSON features for the map's frames (`mapframes.nim`).  Every feature
## says what it is in a property `kind` ("segment") and carries only facts, never colours or widths: the frame's drawing
## decides how things look.  Pure.

import std/json
import ../../library/ui/units
import ../sectors/mapfeatures
import ../../view/map/lines

{.push raises: [].}

type Segment* = object
  id*: int64
  name*: string ## as shown: "Avenida Holanda: Luis Thayer Ojeda → Avenida Los Leones"
  lengthM*: float
  gates*: seq[GateLine] ## its start and its finish
  geometry*: string ## GeoJSON text of the segment's line

proc segmentFeature*(g: Segment): string =
  ## One feature, on one line.  Properties: kind ("segment"), id, name, length_m, facts (what the popup says under the
  ## name: its length), gates (`gatesProperty`).
  let props =
    "\"kind\":\"segment\",\"id\":" & $g.id & ",\"name\":" & escapeJson(g.name) &
    ",\"length_m\":" & $int(g.lengthM + 0.5) & ",\"facts\":" & escapeJson(
      $km(g.lengthM)
    ) & gatesProperty(g.gates)
  "{\"type\":\"Feature\",\"properties\":{" & props & "},\"geometry\":" & g.geometry & "}"
