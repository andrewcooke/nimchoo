## The readings of an activity, stored: heart rate, speed, altitude, position and the rest.
##
## An import step (`importer/steps`): for each reading (the `readings` package, the one place a reading is described: its
## name, title, unit and the values that are readings at all), its values, one a second at most, are kept as arrays
## (`arrays.nim`: the times as gaps, the values as float64s in the reading's unit), a row of `series` for each activity and
## reading it has; the positions (latitude and longitude, a pair) are those the importer's cleaning left.  A value that is
## not a reading is dropped, with a warning.  `stored.nim` reads them back, and the positions by stretch of riding
## (`readTrack`).  The altitude is the device's, as it recorded it: `altitude` blends it with the terrain's.  The speed and
## the distance are the device's (from a wheel, or its own from GPS), not worked out from the positions:
## dev/plot-activity.md says why.  A reading is added in `readings` and in a format's reader (`fit/readings.nim`); no
## fragment is needed.

import ../../../core/[extension, manifest]
import ../importer/steps
import ./step

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(importStepPoint, seriesStep)]

const package* = Package(
  depends: @["bytes", "db", "importer", "readings", "ride", "time", "ui", "warnings"],
  fragments: @[
    fragment("001-schema.sql")
      # series: the readings of an activity as arrays, a row for each activity and reading
  ],
  contributes: contributions,
)
