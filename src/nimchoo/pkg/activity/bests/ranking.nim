## The best times ranked: those of the rides over the same target (`ranks`), for a ride's bests (`summarysection.nim`)
## and for a target's (`ridesection.nim`), which so have the same places.

import ../../resource/db/sqltext
import ../ranks/ranks
import ./targets

{.push raises: [].}

const bestTimes* = Ranked[Target](
  rows: sqlOf(
    "select target as grp, activity_id, start_epoch as at_epoch, elapsed_s as figure from best"
  ),
  better: btLower,
) ## the best times, ranked among those over the same target
