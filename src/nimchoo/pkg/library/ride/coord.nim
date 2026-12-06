## One position of an activity: a second, where, and what the device measured besides (a module of its own, so that
## `clean` needs nothing else).

import std/options
import ../time/time

{.push raises: [].}

type Coord* = object
  t*: UnixTime
  lon*, lat*: float ## degrees
  speed*: Option[float]
    ## metres a second, as the device measured it (from the Doppler shift, so reflections disturb it less than the position);
    ## used by the cleaning when the file has it, and not stored
