## A ride's altitude: the device's and a terrain model's, blended.  Used by everything that needs one.
##
## A bike computer's altitude glitches (settling at switch-on, swings in mid-ride, a level that drifts between rides), and
## those made false climbs; a terrain model is right over hundreds of metres but noisy over tens.  So a ride's altitude is the
## device's plus the terrain's difference from it smoothed over `sigmaM` of distance (`blend.nim`).  This is the only
## place altitude is worked out: a package that needs a ride's altitude asks `blend` (the climbs `rideProfiles`, on its own steps; the plot of an activity `rideLayers`), and never reads the
## device's: neither gets it in the type of the ride's.
##
## * **The terrain** is AWS's Terrain Tiles (SRTM, voids filled; `terraintiles.nim`, the only file that knows the source),
##   fetched a tile (one degree square, about 13 MB) at a time when a ride needs it and kept in the cache (`data/terrain/`).
## * **The table `terrain`** (owned here) holds the raw height of the ground under each position of a track, with the
##   positions' times (`stored.nim`), looked up once, for every ride that lacks them, by the task `terrain` (`kept.nim`, the point `upkeep/tasks`: after an
##   import, and before the climbs are worked out; `ensure.nim`, `fill.nim`).  A ride whose tile cannot be had is left without, never a failure stored.
##   The blend is done when the altitude is read, so σ can change without rewriting anything.
## * **What is done to the heights** (the GMTED2010 terms ask that modifications be described): they are interpolated
##   bilinearly to each position, put on even steps of distance, smoothed by a Gaussian of σ = 100 m and added to the
##   device's altitude (a ride without one takes the smoothed heights).  NOTICE has the tiles' attribution.
## * **The plot of an activity** (`plotframe.nim`): the altitude, a frame of the subject `activity` (`plot/frames`), with
##   the device's and the terrain's faint beside it.
## * **The ascent** (`ascent.nim`): the height a ride climbed, from its altitude smoothed by 10 m more, stored in the table
##   `ride_ascent` by the task `ascent` (for every ride with terrain heights and no ascent: so a change of method, a
##   fragment that empties the table, is caught up by the next run), and offered as the SQL function `ascent_m(activity_id)`
##   (`db/functions`: the stored figure, else worked out) and the value `ascent` of the activities (`--ascent 1000m..`,
##   `--sort ascent`).  Its running total, the height climbed since the start at each step with its time (`climbing`),
##   says what a part of a ride climbed, by the same method.
## * **The profile of a ride** (`profilesection.nim`, a section of the summary of an activity; `drawing.nim`): its
##   altitude drawn in braille at a fixed scale (250 m along and 20 m up for each dot), each character's dots coloured by
##   the gradient there from the theme's scale `gradient` (−12 % to +12 %), with what other packages mark on it (the
##   point `altitude/marks`, `marks.nim`: a stretch with its number, the climbs above as superscripts, the segments below
##   as subscripts); its headline is a sparkline.

import ../../../core/[extension, kinds, manifest]
import ../../registry/upkeep/upkeep
import ./[ascent, kept, marks, plotframe, profilesection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, terrainTask),
    contribute(upkeepPoint, ascentTask),
    profilesection.contribution(),
  ] & plotframe.contributions() & ascent.contributions()

const package* = Package(
  depends: @[
    "bytes", "db", "download", "geo", "importer", "plot", "readings", "ride", "series",
    "subject", "summary", "time", "ui", "upkeep", "user", "zip",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # terrain: the height of the ground under each position of a track; ride_ascent: the height each activity climbed
  ],
  contributes: contributions,
  defines: @[
    pointDecl(
      profileMarkPoint,
      ptkVariant,
      summary =
        "what is marked on the profile of a ride: stretches of it (the climbs above, the segments below), each with its number",
    )
  ],
)
