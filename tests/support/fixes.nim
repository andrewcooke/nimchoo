## A position and the device's altitude there, as the tests of the blend and the climbs build a ride; split into the two
## lists `profileOf` and `blendStretch` take.

import std/options
import nimchoo/pkg/library/time/time
import nimchoo/pkg/spine/importer/coord
import nimchoo/pkg/activity/altitude/[blend, profile]

type Fix* = object
  t*: UnixTime
  lon*, lat*: float ## degrees
  alt*: Option[float] ## the device's, metres

func coords*(fs: openArray[Fix]): seq[Coord] =
  for f in fs:
    result.add Coord(t: f.t, lon: f.lon, lat: f.lat)

func device*(fs: openArray[Fix]): seq[Option[float]] =
  for f in fs:
    result.add f.alt

func profileOf*(fs: openArray[Fix], ground: openArray[Option[float]]): Profile =
  profileOf(fs.coords, fs.device, ground)

func blendStretch*(
    fs: openArray[Fix], ground: openArray[Option[float]]
): seq[Option[float]] =
  blendStretch(fs.coords, fs.device, ground)
