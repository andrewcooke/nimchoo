## The channels: the readings (the `readings` package) kept for each activity, one list from which the import step, the
## storage and the readers are all made.  A channel says how a value is stored (a whole number of steps of a size: the
## speed in mm/s; packed as a byte or two, or as the change from the one before) and which stored values are readings at
## all (the rest are dropped when they are imported, with a warning); its name (in the table `channel_series`), title and
## unit are the reading's.  Pure.

import ../../library/readings/readings
export readings

{.push raises: [].}

type
  ChannelKind* = range[rdHeartRate .. rdDistance]
    ## The readings that are kept as channels (the altitude is the importer's, in `track`).

  Packing* = enum ## How the values are stored.
    pkU8 ## each an unsigned byte
    pkI8 ## each a signed byte
    pkU16 ## each two bytes, unsigned, little-endian
    pkIncrement
      ## each the change from the one before (the first from 0), zigzagged and in LEB128: a cumulative value that grows
      ## by a little a reading (the distance: about 2 bytes a reading, where 4 would hold the total)

  ChannelSpec* = object
    packing*: Packing
    step*: float ## what one stored unit is, in `unit` (0.001 for the speed: mm/s)
    lowest*, highest*: int64
      ## the stored values that are readings; the others are dropped

const specs*: array[ChannelKind, ChannelSpec] = [
  rdHeartRate: ChannelSpec(
    # the field is a byte, whose 255 is FIT's "invalid" (the decoder drops it: a strap that has lost contact writes it);
    # zero is not a heart rate either: nothing known gives it a meaning, and none of the author's readings is zero
    packing: pkU8,
    step: 1.0,
    lowest: 1,
    highest: 254,
  ),
  rdCadence: ChannelSpec(
    # (zero is a reading: not pedalling)
    packing: pkU8,
    step: 1.0,
    lowest: 0,
    highest: 254,
  ),
  rdTemperature: ChannelSpec(packing: pkI8, step: 1.0, lowest: -100, highest: 100),
  rdPower: ChannelSpec(packing: pkU16, step: 1.0, lowest: 0, highest: 65534),
  rdSpeed: ChannelSpec(packing: pkU16, step: 0.001, lowest: 0, highest: 65534),
  rdDistance: ChannelSpec(
    # the device's distance (a wheel's, or its own from GPS: dev/plot-activity.md says why it is preferred)
    packing: pkIncrement,
    step: 0.01,
    lowest: 0,
    highest: 4_294_967_294,
  ),
]

func range*(p: Packing): Slice[int64] =
  ## The values the packing can hold.
  case p
  of pkU8:
    0'i64 .. 255'i64
  of pkI8:
    -128'i64 .. 127'i64
  of pkU16:
    0'i64 .. 65535'i64
  of pkIncrement:
    -(1'i64 shl 61) .. (1'i64 shl 61)
      # (so that no change between two of them, zigzagged, overflows)

func value*(ch: ChannelKind, stored: int64): float =
  ## A stored value in the channel's unit.
  float(stored) * specs[ch].step
