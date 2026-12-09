## Segments: stretches of road that rides are matched to, with the efforts over them and their ranks.
##
## A segment (dev/segments.md) is a stretch of road shared by every user, a copy with its own route (`segment`), and the
## efforts are a ride's passes over it, gate to gate (`effort`).  This package has what every segment has, whatever its
## kind: matching a ride to it (`match.nim`: the gates, the cells round them, `segment_gate_cell`, and the efforts), its
## route (`routes.nim`), its number among those that share its name (`ordinal.nim`, `segment_name_number`) and showing it
## by name (`display.nim`, `shown.nim`), renaming and retiring (`edit.nim`), how much two overlap (`overlap.nim`), making
## and deleting segments (`make.nim`) and the ranks of the efforts (`ranks.nim`).
##
## **A segment's kind is the table of another package that holds it**, an extension table keyed by `segment_id` (deleted
## with the segment by cascade), never a column here: now one kind, a climb (`climbs`).  A package that makes segments
## calls `make.nim` (only this package writes its tables) and adds its own row in the same transaction, and contributes
## to the point `segments/kinds` (`kinds.nim`) how its segments are described.
##
## **The efforts of a ride are a section of the summary of an activity** (`summarysection.nim`, to `summary/sections`): a
## table for each kind, each effort with its time and its places in the last 12 months, all time and at the time
## (`ranks.standings`), the first three places with their medals, gold, silver and bronze (`places.nim`, the theme's
## styles of those names).
##
## **The gates of the segments and the efforts on them are frames of the map of the activities** (`mapframes.nim`:
## `gates`, `efforts`), each segment named as its kind says (`SegmentKind.one`, `name`); the climbs subject draws its
## gates with them (`gatesOf`).

import ../../../core/[extension, manifest]
import ./[kinds, mapframes, summarysection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[summarysection.contribution()] & mapframes.contributions()

const package* = Package(
  depends: @[
    "db", "time", "fold", "geo", "importer", "selection", "summary", "tags", "ui",
    "user", "bundle", "map", "ride", "series",
  ],
  fragments: @[
    fragment("001-schema.sql"),
    fragment("002-name-was.sql"),
      # segment.name_was: a forgotten name, for its number
      # segment, effort, segment_gate_cell (the cells round the gates: a trigger fills it), segment_name_number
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
