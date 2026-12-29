## A ride's altitude: the device's and a terrain model's, blended.  Used by everything that needs one.
##
## A bike computer's altitude glitches (settling at switch-on, swings in mid-ride, a level that drifts between rides),
## and those made false climbs; a terrain model keeps its level but is noisy over tens of metres, and where a road is
## cut into a hillside some metres out over hundreds.  So a ride's altitude is the device's plus the terrain's
## difference from it smoothed over `sigmaM` of distance (`blend.nim`).  This is the only place altitude is worked out:
## a package that needs a ride's altitude asks `blend` (the climbs `rideProfiles`, on its own steps; the plot of an
## activity `rideLayers`), and never reads the device's: neither gets it in the type of the ride's.
##
## * **The terrain** is AWS's Terrain Tiles (SRTM, voids filled; `terraintiles.nim`, the only file that knows the
##   source), fetched a tile (one degree square, about 13 MB) at a time when a ride needs it and kept in the cache
##   (`data/terrain/`).
## * **The table `terrain`** (owned here) holds the raw height of the ground under each position of a track, with the
##   positions' times (`stored.nim`), looked up once, for every ride that lacks them, by the task `terrain` (`kept.nim`,
##   the point `upkeep/tasks`: after an import, and before the climbs are worked out; `ensure.nim`, `fill.nim`).  A ride
##   whose tile cannot be had is left without, never a failure stored.  The blend is done when the altitude is read, so
##   σ can change without rewriting anything.
## * **What is done to the heights** (the GMTED2010 terms ask that modifications be described): they are interpolated
##   bilinearly to each position, put on even steps of distance, smoothed by a Gaussian of σ = 400 m and added to the
##   device's altitude (a ride without one takes the heights smoothed by σ = 100 m).  NOTICE has the tiles' attribution.
## * **The plot of an activity** (`plotframe.nim`): the altitude, a frame of the subject `activity` (`plot/frames`),
##   with the device's and the terrain's faint beside it.  **Under the map of activities**: the altitude and the
##   gradient of each (`map/lines`).
## * **The ascent** (`ascent.nim`): the height a ride climbed, from its altitude smoothed by 10 m more, stored in the
##   table `ride_ascent` by the task `ascent` (for every ride with terrain heights and no ascent: so a change of method,
##   a fragment that empties the table, is caught up by the next run), and offered as the SQL function
##   `ascent_m(activity_id)` (`db/functions`: the stored figure, else worked out) and the value `ascent` of the
##   activities (`--ascent 1000m..`, `--sort ascent`).
## * **What counts as a climb** (`rules.nim`): the limits and the categories that `climbs` and `bests` share.
## * **The profile of a ride** (`profilesection.nim`, a section of the summary of an activity; `drawing.nim`): its
##   altitude drawn in braille at a fixed scale (250 m along and 20 m up for each dot, or in a low window as few metres
##   up as let it fit half of it), each character's dots coloured by the gradient there from the theme's scale
##   `gradient` (−12 % to +12 %); when the cursor is on a row about a part of the ride (a best time, an effort) its axis
##   is brighter there, and it is drawn smaller, by √2 both ways as often as it takes, if that part would be wider than
##   the window; over it is a sparkline of the whole ride, 2.5km a character (more only to fit the window), the part out
##   of sight in `hide`; with the cursor on it, `←` and `→` move the profile.

import ../../../core/[extension, manifest]
import ../../registry/upkeep/upkeep
import ./[ascent, kept, plotframe, profilesection]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[
    contribute(upkeepPoint, terrainTask),
    contribute(upkeepPoint, ascentTask),
    profilesection.contribution(),
  ] & plotframe.contributions() & ascent.contributions()

const package* = Package(
  depends: @[
    "bytes", "db", "download", "geo", "importer", "map", "plot", "readings", "ride",
    "series", "subject", "summary", "time", "ui", "upkeep", "user", "zip",
  ],
  fragments: @[
    fragment("001-schema.sql")
      # terrain: the height of the ground under each position of a track; ride_ascent: the height each activity climbed
  ],
  contributes: contributions,
)
