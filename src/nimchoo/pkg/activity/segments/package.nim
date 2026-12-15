## Segments: the stretches of road ridden often, found in the rides and named by their roads.
##
## **Found** (`detect.nim`, `work.nim`; the task `segments` of `upkeep/tasks`, after an import): the cells the rides went
## through (`route_cell`), coarsened to 200 m, give the steps from cell to cell that enough rides made (a weak branch
## beside a strong one is noise, as a track along the edge of a cell jitters); the steps are joined into chains between
## the junctions, and a chain of 500 m or more is made a segment, its route cut from the ride through it of median
## length, unless half of it lies along a stored sector already (a climb, or a segment found before).  Each chain is
## looked at once (`segment_chain`); a segment is only made, never changed, and the rides of every user find them
## together, as the climbs.  "Enough" falls in passes, 20 rides, then 10, 5 and 3, each adding roads the ones before
## did not: a road ridden often is found whole before a lower limit lets in the branches that would cut it.  A segment
## is a sector (`sectors`, which has its route, name and efforts) with a row in `segment`; `segment` and `segment_chain`
## are the tables this package owns.
##
## **Named** (`naming.nim`, the task `segment-names`) by the road along most of it and the roads that cross at its ends
## (`roads`: OpenStreetMap's, fetched by the tile where they are needed and kept): "Avenida Holanda: Luis Thayer Ojeda →
## Avenida Los Leones"; with no road, by what it is in or near (`sectors/lastresort.nim`).  The segments are a kind of
## sector (`sectorkind.nim`, to `sectors/kinds`): the efforts section of the summary (`sectors`) describes them, the
## selected first.
##
## **The segments are a subject** (`subject.nim`): each user has a segments selection (their rows of `sectors/chosen`,
## `chosen.nim`), which an import makes the segments of the new activities (`imported.nim`, to `importer/after`), as the
## climbs selection is the climbs', and which the map shows (`nch map segments`: `mapframes.nim`).

import ../../../core/[extension, manifest]
import ../../spine/importer/after
import ../../registry/upkeep/upkeep
import ./[imported, kept, mapframes, sectorkind, subject]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, segmentsTask),
    contribute(upkeepPoint, segmentNamesTask),
    contribute(afterImportPoint, selectNewSegments),
    subject.contribution(),
    sectorkind.contribution(),
  ] & mapframes.contributions()

const package* = Package(
  depends: @[
    "activities", "cache", "db", "geo", "importer", "map", "names", "profiling", "ride",
    "roads", "sectors", "series", "subject", "ui", "upkeep", "user",
  ],
  fragments: @[fragment("001-schema.sql")], # segment, segment_chain
  contributes: contributions,
)
