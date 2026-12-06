## A user's heart-rate zones: the upper limits of zones 1 to 5, as percentages of the threshold heart rate.  How they are
## written (`68,83,94,105,121`), read and checked; and `Heart`, what a heart rate is judged by.  Pure.

import std/[options, strutils]
import ../../library/args/args
import ../../library/ui/units

{.push raises: [].}

type Zones* = array[5, float]
  ## upper limits of zones 1 to 5, percent of the threshold heart rate, increasing

type Heart* = object
  ## what a heart rate is judged by: the user's threshold heart rate, and their zones
  fthr*: int
  zones*: Zones

const defaultZones*: Zones = [68.0, 83, 94, 105, 121]
  ## British Cycling's: a user's zones until they give others

func parseZones*(text: string): Option[Zones] =
  ## Five percentages, separated by commas, above 0 and increasing.
  let parts = text.split(',')
  if parts.len != 5:
    return none(Zones)
  var z: Zones
  for k, part in parts:
    if not parseFloatIn(part, 0.0, 1000.0, z[k]):
      return none(Zones)
  if z[0] <= 0:
    return none(Zones)
  for k in 1 .. 4:
    if not (z[k - 1] < z[k]):
      return none(Zones)
  some(z)

func showZones*(z: Zones): string =
  ## As `parseZones` reads them, so that what is shown can be given back.
  for k, x in z:
    if k > 0:
      result.add ','
    result.add plainNumber(x)
