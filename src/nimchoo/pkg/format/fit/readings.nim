## The readings (the `readings` package) in FIT's words: the fields of a `record` that hold each, the first a record has
## winning (`enhanced_speed`, which holds more, before `speed`).  The only place that names them; the profile has
## already scaled each to the reading's unit.

import std/options
import ../../library/readings/readings
import ./records

{.push raises: [].}

const readingFields*: array[ScalarReading, seq[string]] = [
  rdHeartRate: @["heart_rate"],
  rdCadence: @["cadence"],
  rdTemperature: @["temperature"],
  rdPower: @["power"],
  rdSpeed: @["enhanced_speed", "speed"],
  rdDistance: @["distance"],
  rdAltitude: @["enhanced_altitude", "altitude"],
]

const positionFields* = (lat: "position_lat", lon: "position_long")
  ## the fields of a position, in semicircles

func firstNum(r: Record, name: string): Option[float] =
  ## The first element of a numeric field (none if the record lacks it, or the element has no value).
  let f = r.field(name)
  if f.isSome:
    case f.get.kind
    of vkInt:
      if f.get.ints.len > 0 and f.get.ints[0].isSome:
        return some(float(f.get.ints[0].get))
    of vkFloat:
      if f.get.floats.len > 0:
        return f.get.floats[0]
    of vkString:
      discard

func reading*(r: Record, rd: ScalarReading): Option[float] =
  ## The value of a reading in a record: of the first of its fields that the record has.
  for name in readingFields[rd]:
    result = r.firstNum(name)
    if result.isSome:
      return
