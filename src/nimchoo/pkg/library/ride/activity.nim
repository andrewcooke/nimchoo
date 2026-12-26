## An activity as `finish` makes it of a recording: one session of a file, or one part of it, with its positions
## cleaned, its riding and its breaks.

import std/options
import ../time/time
import ./[coord, recording, stretch]
export recording.Devices

{.push raises: [].}

type ActivityData* = object
  ## One session of a file, or one part of it: a session is cut at each break longer than `splitS` (`finish.parts`).
  session*: int ## position of the session in the file
  part*: int ## which part of the session, from 0: almost always 0, the whole session
  startT*, endT*: UnixTime
  utcOffsetS*: Option[int] ## the zone its file gives (`Recording.utcOffsetS`)
  sport*, subSport*: Option[string]
    ## not stored by the importer: given to the import steps (`tags` makes it a tag)
  devices*: Devices
    ## what recorded its file (`Recording.devices`): not stored by the importer, given to the import steps
  distanceM*: Option[float]
    ## the ground covered, ours (`finish.distanceOf`): not the file's total, which covers the whole file
  coords*: seq[Coord] ## in time order, one per second at most, cleaned (`clean.nim`)
  samples*: Samples ## the readings
  riding*: Span
    ## from the first start of the timer to its last stop (without the bits at either end in which
    ## nothing was ridden: no position and no increase of the distance), covering all coords
  breaks*: seq[Break] ## inside the riding, in time order (see stretch.nim)

func stretches*(a: ActivityData): seq[Span] =
  ## The activity's stretches of riding (stretch.nim).
  stretchesOf(a.riding, a.breaks)
