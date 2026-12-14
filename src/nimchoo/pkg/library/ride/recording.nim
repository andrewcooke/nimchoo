## What a format's reader gives of a file: the `Recording`, as the file says it, before anything is sorted, cleaned or
## cut (`finish.nim` does that, the same for every format).

import std/options
import ../readings/readings
import ../time/time
import ./[coord, stretch]

{.push raises: [].}

type
  Sample* = object ## One reading of one field.
    t*: UnixTime
    v*: float

  Samples* = array[ScalarReading, seq[Sample]]
    ## The readings of an activity that are one number: in time order, one per second at most (the positions are
    ## the activity's `coords`).

  Fix* = object ## A position as the file has it.
    coord*: Coord
    index*: int
      ## which record it came from, in the file's order (of several in one second the last is kept)
    offset*: int ## where in the file, for warnings

  RawSample* = object ## One value of one reading as the file has it.
    reading*: ScalarReading
    sample*: Sample
    index*: int ## which record it came from, as `Fix.index`

  TimerEvent* = object
    t*: UnixTime
    running*: bool ## a start (true) or a stop (false)
    trigger*: Trigger

  SessionHead* = object ## A session as the file describes it.
    startT*, endT*: UnixTime
    sport*, subSport*: Option[string]
      ## in the program's words where the reader knows them (`sport.nim`), else the file's own

  Devices* = object
    ## What recorded a file, in the words of its format: the head unit, and the sensors outside it that it was
    ## connected to (not those inside it: its GPS, its barometer).
    unit*: Option[string]
      ## the head unit's product ("edge_130_plus"); none if the file does not say
    sensors*: seq[string]
      ## the kinds of the outside sensors that the format names ("bike_speed", "heart_rate"), each once, in order of
      ## name

  Recording* = object
    sessions*: seq[SessionHead]
      ## in the file's order (an activity's `session` is its place here)
    fixes*: seq[Fix] ## in any order
    samples*: seq[RawSample] ## in any order
    timer*: seq[TimerEvent] ## in any order
    devices*: Devices
    utcOffsetS*: Option[int]
      ## the device's clock less UTC (seconds), as the file says it: the zone the ride was in; none if it does not say
