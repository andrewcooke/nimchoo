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
## calls `make.nim` (only this package writes its tables) and adds its own row in the same transaction.

import ../../core/manifest

const package* = Package(
  depends: @["db", "fit", "fold", "geo", "importer", "selection", "tags", "user"],
  fragments: @[
    fragment("001-schema.sql")
      # segment, effort, segment_gate_cell (the cells round the gates: a trigger fills it), segment_name_number
  ],
)
