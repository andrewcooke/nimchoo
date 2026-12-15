## Segments: stretches of road that rides are matched to, with the efforts over them and their ranks.
##
## A segment is a stretch of road shared by every user, a copy with its own route (`segment`), and the
## efforts are a ride's passes over it, gate to gate (`effort`).  This package has what every segment has, whatever its
## kind: matching a ride to it (`match.nim`: the gates, the cells round them, `segment_gate_cell`, and the efforts;
## `efforts.nim`: every ride matched once to every segment, by the task `efforts` of `upkeep/tasks` and as a segment is
## made, `efforts_done`), its
## route (`routes.nim`), its number among those that share its name (`ordinal.nim`, `segment_name_number`) and showing it
## by name (`display.nim`, `shown.nim`), renaming and retiring (`edit.nim`), how much two overlap (`overlap.nim`), making
## and deleting segments (`make.nim`), the last resort of their naming (`lastresort.nim`: the park they are in, the hill,
## the park or the town they are near) and the ranks of the climbs' listing (`ranks.nim`: a user's attempts, the people's
## bests).
##
## **A segment's kind is the table of another package that holds it**, an extension table keyed by `segment_id` (deleted
## with the segment by cascade), never a column here: now one kind, a climb (`climbs`).  A package that makes segments
## calls `make.nim` (only this package writes its tables) and adds its own row in the same transaction, and contributes
## to the point `segments/kinds` (`kinds.nim`) how its segments are described.
##
## **The efforts of a ride are a section of the summary of an activity** (`summarysection.nim`, to `summary/sections`): a
## table for each kind, each effort with its time and its places among the rider's efforts on the segment by period, and
## their medals (`ranks`, which ranks them).
##
## **The gates of the segments and the efforts on them are frames of the map of the activities** (`mapframes.nim`:
## `gates`, `efforts`), each segment named as its kind says (`SegmentKind.one`, `name`); the climbs subject draws its
## gates with them (`gatesOf`).

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[efforts, kinds, mapframes, summarysection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(upkeepPoint, effortsTask), summarysection.contribution()] &
    mapframes.contributions()

const package* = Package(
  depends: @[
    "db", "time", "fold", "geo", "importer", "ranks", "selection", "summary", "tags",
    "ui", "user", "cache", "map", "ride", "series", "upkeep", "profiling", "lookup",
    "names", "roads",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # segment.name_was: a forgotten name, for its number
      # segment, effort, segment_gate_cell (the cells round the gates: a trigger fills it), segment_name_number,
      # efforts_done (the activities matched)
  ],
  defines: @[
    pointDecl(
      segmentKindPoint,
      ptkVariant,
      summary =
        "the kinds of segment, from the packages whose tables make them: how their segments are described",
    )
  ],
  contributes: contributions,
)
