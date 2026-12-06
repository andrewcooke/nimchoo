## The activity's own figures, as values of the subject `activities` (`subject/values`): its distance, its active time and
## its elapsed time, read from the importer's columns of the activity (`a`).  Each gives a range option, a key of `--sort`,
## a column and a total of `nch activities`, as a value from any other package does.

import std/options
import ../../../core/[extension, markup]
import ../../resource/db/sqltext
import ../../spine/importer/active
import ../../registry/subject/values

{.push raises: [].}

func distanceValue*(): Value =
  ## The distance: the device's, else along the positions.
  Value(
    subject: "activities",
    name: "distance",
    quantity: quDistance,
    descending: true,
    help: ~"distance",
    first: ~"the longest first",
    total: toSum,
    shown: true,
    strayBelow: some(50.0), # (shows as 0.0)
    sql: sqlOf("a.distance_m"),
  )

func activeValue*(): Value =
  ## The time the timer ran (as Strava's moving time).
  Value(
    subject: "activities",
    name: "active",
    quantity: quDuration,
    descending: true,
    help: ~"active time (while the timer ran)",
    first: ~"the most active time first",
    total: toSum,
    shown: true,
    strayBelow: some(30.0),
    sql: sqlOf(activeSql()),
  )

func elapsedValue(): Value =
  ## The time from the start to the end.
  Value(
    subject: "activities",
    name: "elapsed",
    quantity: quDuration,
    descending: true,
    help: ~"elapsed time (from start to end)",
    first: ~"the most time from start to end first",
    total: toSum,
    shown: false,
    sql: sqlOf("(a.end_epoch - a.start_epoch)"),
  )

proc contributions*(): seq[Contribution] =
  ## The activity's own values.
  @[
    contribute(valuePoint, distanceValue()),
    contribute(valuePoint, activeValue()),
    contribute(valuePoint, elapsedValue()),
  ]
