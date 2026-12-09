## What a ride's device measures, named by meaning: heart rate, speed, altitude, ...
##
## The vocabulary that a format's reader, the importer and the packages that store and show readings share, so that none
## of them speaks in one format's terms (FIT's field names are `fit`'s alone).  Each reading says its name, its title
## and its unit; a reader gives values in that unit.  How a reading is stored is not here.  `medians.nim`: the median of
## the readings near each, by which a spike of a sensor is told apart (the heart rate's faults, `ff`; the greatest speed,
## `activities`).

import ../../../core/manifest

const package* = Package(depends: @[], fragments: @[])
