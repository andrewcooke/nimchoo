## The channels of an activity: heart rate, cadence, temperature, power, speed and distance.
##
## An import step (`importer/steps`): for each channel of the list (`kinds.nim`: which readings are kept, and how each is
## stored; its name, title and unit are the reading's, the `readings` package), its readings, one a second at most, are
## kept as arrays (`series.nim`), a row of `channel_series` for each activity and channel it has.  A
## value outside a channel's stored range is dropped, with a warning.  `stored.nim` reads them back (`ff` works the
## training impulse out of the heart rate).  The speed and the distance are the device's (from a wheel, or its own from
## GPS), not worked out from the positions: dev/plot-activity.md says why.  A channel is added by adding it to the list
## (and to `readings`, and to `fit`'s fields for it; no fragment is needed); a channel that needs handling of its own can
## be a package of its own, as this one is.

import ../../../core/[extension, manifest]
import ../../spine/importer/channel
import ./step

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(importStepPoint, channelsStep)]

const package* = Package(
  depends: @["bytes", "db", "importer", "readings", "time", "ui", "warnings"],
  fragments: @[
    fragment("001-schema.sql") # channel_series: the readings of each channel as arrays
  ],
  contributes: contributions,
)
