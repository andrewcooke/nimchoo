## Bests: each ride's fastest stretch over set distances and up each category of climb, ranked.
##
## **The targets** (`targets.nim`, written once): 10, 25, 50, 75, 100 and 150 km of the ride's distance, and the gains
## from which a climb is of each category (`altitude/rules`: +80, +160, +320, +640 and +800 m, for 4cat, 3cat, 2cat,
## 1cat and Hcat).  **A ride's best over a distance** is the stretch of it that covers it in the least time, stops
## included (`windows.nim`: two pointers over the running total, the end interpolated so that it covers the target
## exactly).  The distance is the ride's running distance, as the import stored it (`ride/finish.runningDistance`).
## **Its best over a gain** is its fastest climb of that height (`gains.nim`), by the rules and in the altitude that the
## climbs are found by: the height from its start to its end (not the ascent, which adds up every rise), no descent on
## the way of more than a tenth of it, and no less steep than a climb.  It need not be a climb that is in the catalogue,
## nor all of one.
##
## **Kept** in `best` (a row for each target a ride reaches) and `bests_done` (the rides looked at), the tables this
## package owns, by the task `bests` (`kept.nim`, the point `upkeep/tasks`: after `terrain`; an import runs it, and the
## summary asks for it).  A ride with positions and not yet the heights of the ground under them waits.
##
## **A section of the summary of an activity** (`summarysection.nim`, to `summary/sections`): a row
## for each target the ride reached, its time, where in the ride it began (the distance and the time from the start)
## and its places among the rider's bests over the target, with their medals (`ranks`).
##
## **The targets are a subject** (`subject.nim`, to `subject/subjects`), so that the page of the subjects lists them,
## each with its best time, and each has a page, which a ride's bests open too: **the rides ranked by their best time
## over it** (`ridesection.nim`, to `summary/sections`; the table is that of the attempts on a climb,
## `activities/rankedrides`).  Those selected are those that the selected activities reached, as the tags are, and the
## page says so ("7 via activity selection"); the time and the rides beside each are of all the user's.  They have no
## command, as they are fixed, and no map of their own: that of the ride on the cursor's row shows where it was.
##
## **A value of the activities** (`besttime.nim`, to `subject/values`), of one item, the target: `nch activities
## --best-time 50km ..1h40m`, `--sort best-time:+640m` or `best-time:1cat` (the fastest first), and a column of each
## ride's best.

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[besttime, kept, ridesection, subject, summarysection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, bestsTask),
    summarysection.contribution(),
    subject.contribution(),
    ridesection.contribution(),
    besttime.contribution(),
  ]

const package* = Package(
  depends: @[
    "activities", "altitude", "db", "importer", "lookup", "ranks", "readings",
    "selection", "series", "subject", "summary", "ui", "upkeep", "user",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # best: a ride's best time over each target; bests_done: the rides looked at
  ],
  contributes: contributions,
)
