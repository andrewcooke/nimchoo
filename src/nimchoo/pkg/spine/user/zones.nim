## A user's heart-rate zones, three to nine: the upper limits of all but the last, as percentages of the threshold heart
## rate.  How they are written (`68,83,94,105,121`: six zones), read and checked; and `Heart`, what a heart rate is
## judged by.  Pure.

import std/[options, strutils]
import ../../library/args/args
import ../../library/ui/units

{.push raises: [].}

const
  minEdges* = 2 ## three zones at least
  maxEdges* = 8 ## nine at most

type Zones* = object
  ## the upper limits of the zones but the last, percent of the threshold heart rate: `minEdges` to `maxEdges` of them,
  ## above 0 and increasing (made only by `zonesOf`, which checks)
  edges: seq[float]

type Heart* = object
  ## what a heart rate is judged by: the user's threshold heart rate, and their zones
  fthr*: int
  zones*: Zones

const defaultZones* = Zones(edges: @[68.0, 83, 94, 105, 121])
  ## British Cycling's six: a user's zones until they give others

func edges*(z: Zones): seq[float] =
  ## The upper limits of the zones but the last, increasing.
  z.edges

func count*(z: Zones): int =
  ## How many zones there are: one more than the edges (the last above the last edge).
  z.edges.len + 1

func limits*(h: Heart): seq[int] =
  ## Where each zone but the first starts, in whole beats per minute, rounded down as a Garmin has them (so that the
  ## time in each zone is what the device says): a heart rate at a limit is in the zone above it.
  for edge in h.zones.edges:
    result.add int(edge * float(h.fthr) / 100)

func zonesOf*(edges: seq[float]): Option[Zones] =
  ## The zones with these upper limits, if there are `minEdges` to `maxEdges` of them, above 0 and increasing.
  if edges.len < minEdges or edges.len > maxEdges or edges[0] <= 0:
    return none(Zones)
  for k in 1 ..< edges.len:
    if not (edges[k - 1] < edges[k]):
      return none(Zones)
  some(Zones(edges: edges))

func parseZones*(text: string): Option[Zones] =
  ## Percentages separated by commas (`zonesOf`): `68,83` or `68%,83%`.
  var edges: seq[float]
  for part in text.split(','):
    var x: float
    if not parseFloatIn(part.withoutUnit("%"), 0.0, 1000.0, x):
      return none(Zones)
    edges.add x
  zonesOf(edges)

func showZones*(z: Zones): string =
  ## As `parseZones` reads them, so that what is shown can be given back.
  for k, x in z.edges:
    if k > 0:
      result.add ','
    result.add plainNumber(x)
