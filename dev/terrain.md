# A ride's altitude: the device's and a terrain model's, blended (the design, 2026-11-28)

Done (2026-11-30): steps 1 to 5.  σ stays 100 m (step 4).  The history is in dev/HISTORY.md.  Each step is built only with the author's approval.

## Why

The map of climbs shows climbs in the flat part of Providencia (between latitudes -33.41686 and -33.43710 and
longitudes -70.61132 and -70.58467).  They are not there: they come from glitches in the device's altitude, which
`climbs/profile.nim` uses as it is, on the belief that a bike computer's altitude is barometric and clean.  It is not
(measured 2026-11-28, from `nch.db`):

* **The rides over a false climb do not climb.**  Each stored climb was found on one ride; the others that follow its
  route get efforts on it.  #47 Providencia₂ (stored 82 m, 20 %) has 173 efforts with a median net gain of **2 m**
  (from -39 m to +60 m); #150 Cerro San Luis₅ (106 m) 44 efforts, median 4 m.  Of the 105 climbs with three efforts or
  more, 12 have a median effort gain under half their stored gain; the worst 7 are all here.  Real climbs agree within
  a few metres (Cerro San Cristóbal₉: stored 225 m, efforts 230 m).
* **Two kinds of glitch.**  *Settling* at switch-on: ride 757's "climb" (#126, 237 m at 16 %) starts 6 s into the ride,
  the altitude rising from 364 m to 620 m in 4 minutes and then flat (with a step of 38 m in 7 s on the way).
  *Swings* in mid-ride: ride 556 falls 87 m in 18 s and comes back within about two minutes.
* **The level drifts between rides.**  The start of #47 reads from 437 m to 938 m over 304 rides; the plot of activities
  overlaid from their starts already shows lines hundreds of metres apart on the same road.
* The false climbs' stored gains sit just above the 80 m a climb needs: a glitch only has to be a little bigger than
  that to make one.

Confirming a climb by the other rides over it (proposed first) was rejected: often there are no other rides,
especially for a swing in mid-ride.  A terrain model was already on TODO.md.

## The terrain model on the false and the real climbs

The SRTM tile for Santiago (`S34W071`), interpolated bilinearly along each stored climb's route:

| climb | stored gain (device) | terrain: net gain | terrain: range |
|---|---|---|---|
| #47 Providencia₂ | 82 m | 3 m | 619–630 m |
| #150 Cerro San Luis₅ | 106 m | 5 m | 630–641 m |
| #126 near Providencia₃ | 237 m | 10 m | 615–632 m |
| #141 Cerro San Luis₄ | 81 m | 19 m | 626–655 m |
| #161 Cerro San Cristóbal₉ | 225 m | 228 m | 601–838 m |
| #181 Cerro San Cristóbal₁₁ | 181 m | 179 m | 640–829 m |
| #22 El Arrayán₁ | 81 m | 80 m | 876–959 m |

All 11 suspect climbs in the box are flat (1 to 19 m net); the real ones agree with the device.  The raw terrain is
noisy at small scales (the rises along San Cristóbal₉ add up to 506 m for 228 m of climb), so it is smoothed.

## Decisions

### 1. One altitude for a ride, used by everything

`nch plot activity` draws the altitude (`activities/activityframes.nim`, the frame `altitude`), today the device's.  If
climbs used another altitude, a climb could stand on a ride whose plotted line is flat.  So the question is **what a
ride's altitude is**, answered in one place (a package that owns it), and climbs and the plot both use it.  Nothing
else works altitude out.

### 2. The blend: the terrain above a scale, the device below it

Options considered: the terrain only (smoothed); a blend; a choice per ride (choochoo: the device shifted to the
terrain's level when the two agree, else the terrain: a threshold, and one swing condemns a ride).  **Chosen: the
blend** (the author's suggestion), a complementary filter over distance:

    altitude = device + smooth_σ(terrain − device)

Above σ it follows the terrain (the level, drift, settling, swings); below σ it keeps the barometer's detail (short
ramps, humps, a bridge rather than the river under it).  A ride without altitude (139 rides, 101 of them in 2019) is
the same formula without the device's term: the terrain smoothed by σ.  Every ride gets an altitude of the same kind
above σ.

Done over distance (resampled every 5 m, as `climbs/profile` does), within each stretch of riding (never across a
break).  Measured on the rides (net gain per effort, median [min..max], at most 40 rides a climb):

| climb, σ = 100 m | stored | device | terrain only | blend |
|---|---|---|---|---|
| #47 Providencia₂ (false) | 82 | 2 [−39..60] | 4 [2..5] | 4 [−1..14] |
| #150 Cerro San Luis₅ (false) | 106 | 2 [−39..24] | 6 [4..6] | 4 [−10..13] |
| #126 near Providencia₃ (false, settling) | 237 | 226 | 4 | 31 |
| #161 San Cristóbal₉ (real) | 225 | 230 [224..244] | 221 [216..223] | 228 [224..233] |
| #22 El Arrayán₁ (real) | 81 | 82 [70..89] | 79 [75..82] | 81 [72..84] |

* Swings go; real climbs keep their gain.
* **A step in the device's altitude is the weakness**: it leaves a blip about σ wide and up to the step's height.  #126
  falls from 226 m to 16 m (σ = 25 m), 22 m (50 m), 31 m (100 m): under the 80 m a climb needs, not gone.  No step
  detector unless the rebuilt catalogue shows a false climb made by one (then look at it, do not guess a threshold now).
* σ trades the terrain's noise against the device's faults: at σ = 25 m the rises along San Cristóbal₉ add up to 336 m
  for 226 m of climb; at 100 m, 242 m (the device: 231 m).
* Below about 100 m the barometer adds little to the climbs (blend and terrain differ by a few metres); the difference
  is in the plotted line.

**The device's detail is clipped** (decided 2026-11-30, after looking at the plots with the faint lines): the blend is
also `smooth_σ(terrain) + (device − smooth_σ(device))`, and the second term, the device's detail, is clipped point by
point to ±15 m (`blend.detailCapM`).  Why: the device also glitches by hundreds of metres over hundreds of metres, which σ
lets through: of the 168 rides whose device strays more than 50 m from the terrain's level somewhere, 105 do so in the first
5 minutes (settling at switch-on: 1,384 m against the ground's 605 m on 2016-11-20, converging over about 800 m) and 63 later
(where the GPS is poor: all five worst are among the tall buildings from Costanera Center to Nueva Las Condes, the author's
guess, confirmed).  The blend was still off by up to 237 m.  Options were a ramp from the terrain over the start (the
author's: covers only the starts, and needs about 1 km), a detector of a fast-changing difference (a threshold and more
code), or the clip (chosen).  A clip and not a cut to the terrain: a cut makes a cliff of up to the cap in one step, which
the climbs would read as a gradient; a clip never jumps, and leaves everything under the cap exactly (the author worried
that a cap would smooth the starts and ends of climbs: it does not, it averages nothing).  The cap: a road's corner gives
about 0.4 σ Δg (8 m for a change of 20 %); on the 561 rides whose device keeps within 30 m of the terrain's level, 99.99 %
of the detail is under 9.7 m and 48 points of 3.9 million are over 15 m.  The climbs rebuilt with it: 166 (167 without);
one climb of seven overlapping ones near El Arrayán went (+115 m, 14 efforts), one gain went from 102 m to 98 m; everything
else is unchanged within 3 m.
Inside a long glitch the line is the smoothed terrain plus the device's own short wiggles there (its smoothed line follows
the glitch, so the detail is not +15 m throughout: +15 m where it rises, -15 m where it falls, noise between).  Seen on
2020-10-13 and left as it is (the author, 2026-11-30): it stays within the cap.

**σ starts at 100 m** and is chosen properly in step 4: by the confirmed climbs (those whose efforts agree with their
stored gain: about 90, a reference for the gains) and by plotted rides for the author to look at (no ground truth for
the line).  It is a constant, not an option.

### 3. The source: AWS Terrain Tiles (SRTM), to be confirmed in step 1

* **Terrain Tiles** (`https://s3.amazonaws.com/elevation-tiles-prod/skadi/S34/S34W071.hgt.gz`, the registry of open
  data on AWS): SRTM at 1 arc-second (about 30 m), voids filled; no login; one tile a degree square, 3601 × 3601
  big-endian 16-bit metres (`S34W071` covers latitudes -34 to -33 and longitudes -71 to -70, row 0 at the north edge;
  -32768 is no height), gzipped (13 MB, 26 MB inflated: checked 2026-11-28, last changed 2016).  Read with zippy, which
  the program has.  SRTM is public domain; the tile set has an attribution list for some regions: **read it first**.
* Copernicus GLO-30 (also on AWS, no login, 42 MB a tile): newer, but a tiled compressed GeoTIFF (a TIFF reader by hand,
  or libtiff/GDAL, neither installed), a surface model that may include buildings in Providencia, and attribution.
  Measure it against the same climbs only if Terrain Tiles prove poor.
* NASA's own SRTM needs a login, which defeated choochoo's automation.

The author's rides start in about 3 tiles.

**Checked 2026-11-28 (step 1), and accepted by the author:**

* **Licence.**  The registry of open data gives the tile set's licence as tilezen/joerd's `docs/attribution.md`: one
  list of required attribution for all its sources (SRTM, GMTED2010, ETOPO1, 3DEP, EU-DEM, and national models for
  Australia, Austria, Canada, Mexico, New Zealand, Norway, the United Kingdom; plus "Mapzen" for its hosted service).
  None is non-commercial or restrictive: public domain, CC BY, open government licences.  **NOTICE takes the whole
  list** and "Mapzen", not only the lines for where the author has ridden (otherwise the credits would depend on the
  rides).  GMTED2010's terms ask anyone who modifies the data to describe the modifications: the package's
  documentation says what it does to the heights (interpolation, smoothing, the blend).
* **The bucket is static and unmaintained** ("managed by Mapzen, a Linux Foundation project"; tiles last changed 2016;
  a copy in an EU region, `elevation-tiles-prod-eu`).  The heights will not change and the program keeps the tiles it
  downloads, so the only risk is the bucket going before a tile is fetched: accepted.  The source is behind an
  interface for that reason (decision 5).
* **The sea.**  Every tile exists, also over open sea (`S34W080`), with no "no height" values in the four opened: over
  the sea a tile holds the **depth of the seabed** (ETOPO1: to −4,551 m in `S34W080`, −5,724 m in `S34W073`).  Off Viña
  del Mar and Cartagena it is −10 to −30 m within a few hundred metres of the shore, so a ride on a beach road may pick
  up a few metres by interpolation, which the smoothing mostly hides.  One ride of the author's goes west of −71.3°.
  Nothing is clipped unless a coastal ride shows a problem.

### 5. The source is behind an interface

Everything that is Terrain Tiles' own (its `Source`, the tile of a position, the reader of `.hgt`) is in one file,
which offers the height at a position (`Option[float]`); the rest of the package (the stored arrays, the blend) uses
only that.  Another source (Copernicus) is another file of the same shape.  An extension point (sources contributed by
other packages) only if two sources are ever wanted at once (a better national model for one country, say).  No
version is recorded (decided 2026-11-30, as for the climbs the day before, d98effd): a change of source is a rebuild of
the database.

### 4. Stored: the raw terrain height of each position

The plot is live (made again on every request), so working out the terrain on demand would inflate a 26 MB tile per
request.  So the terrain height of each position of a track is stored, once, as an array.  It is raw: the blend is
done when the altitude is read, so σ can change without rewriting anything.  The arrays are never changed once written.

* **The heights carry their own times** (decided 2026-11-30): the rule that per-second data is referred to by time,
  never by index (dev/REVIEW.md, appendix A) holds, so the array does not depend on how `track` lays out its
  positions.  The times are coded as `channel_series` codes them (gaps in LEB128, about a byte a position: ~6 MB for
  the author's 6.2 M positions) and the code is shared; a position with no height (a void) is simply left out.  The
  heights are decimetres as zigzag increments in LEB128 (about a byte each: the terrain changes slowly), which also
  has no lower limit (`alt_fit` stops at −500 m, and over the sea a tile gives the seabed).
* **When**: a step of `importer/after`, before the climbs' (which depend on it), and, for rides that lack them, before
  the climbs are worked out by any command (the lazy path is given the downloads).
* **A ride with no heights stored** (offline, or a tile that cannot be had): warn and leave the work undone, never
  store a failure.  Its climbs wait (it is not marked done, so it is looked at again), and the plot draws no altitude
  for it (the frame's summary says so): never the device's alone, which would be a second altitude.
* **The tiles** are kept as they come (`.hgt.gz`, about 13 MB) in the cache (`data/terrain/`) and inflated once per run,
  in memory while the heights are filled (26 MB a tile).

## What changes for the author

* The climbs catalogue is rebuilt (`nch climbs --all --delete`): numbers and names may
  change (no name is given by hand today); the false climbs go; gains and gradients are those of the blend; the rides
  without altitude get climbs.
* `nch plot activity` draws the blended altitude.
* A few tiles are downloaded once, about 13 MB each, kept in the cache (`data/terrain/`).

## Steps

1. **Licence and source.**  Done 2026-11-28 (decision 3): Terrain Tiles, the whole attribution list in NOTICE.
2. **A package that owns a ride's altitude** (`altitude`, decided 2026-11-30): behind the interface of decision 5, a `Source`
   in `download/sources.nim`, the tile of a position (the floor of latitude and longitude, `N`/`S`, `E`/`W`); a reader that refuses a file of the wrong
   size (an `NchError`) and reads -32768 as no height; `elevation(coord): Option[float]`, bilinear; its table of terrain
   heights per track, filled at import and lazily; the blend (one function: a ride's altitude, per stretch, over
   distance).  Tests on a small tile made by hand (edges, corners, the four hemispheres, missing heights) and on the
   blend (a step, a drift, a ride without altitude).
   **Done 2026-11-30** (the `altitude` package; on the way, the download handle moved out of `names`, a `Source` says its
   format, gzip files are read and fuzzed, the gaps of the arrays' times are shared with `channels`).  Measured on the
   author's database (1,114 rides, 6,244,946 positions): filled in 15.8 s with 270 MB at most, five tiles fetched (49 MB
   in the cache: S34W071, S34W072, S33W071, N53W002, N54W002); every position has a height (no voids); the table takes
   12.5 MB (6.2 MB of times, 6.3 MB of heights: 2 bytes a position); `rideAltitude` of every ride in 4.3 s (3.9 ms a ride).
   For now the heights are filled only after an import that brings new activities; the lazy path comes with step 3.
3. **Climbs and the plot on it.**  `climbs/profile.nim` takes the ride's altitude from the package; the `altitude`
   frame too.  Rebuild the climbs.
   **Done 2026-11-30** (also: `altitude/ensure.nim` fills the heights before the climbs are worked out, and
   `ensureClimbs` stops at the first ride without them, so the catalogue does not depend on which tiles could be had
   when; the text of step 5 that described the device's altitude was changed with the code).  The author's climbs
   rebuilt in 19 s: 167 climbs (184 before), 3,589 efforts (4,531).  None of the 7 climbs that started in the box of
   flat Providencia is left, and none came in their place; all the climbs named Providencia, five of six named Cerro
   San Luis, three of five named near Providencia are gone.  Long climbs agree (Farellones 1,064 to 1,213 m before,
   1,052 to 1,125 m after; Cuesta de Chacabuco 659 m and 677 m; Cerro El Medio 893 m and 888 m).  To look at in step 4:
   some climbs are gone or changed whose names suggest real ones (Cerro La Botica, 327 m; Cerro Los Pirques, 122 m):
   renamed, joined to a neighbour, or lost.
4. **Choose σ** (decision 2).  **Done 2026-11-30: σ stays 100 m.**  Measured on the 66 climbs with five efforts or more:
   the spread of a climb's gain between rides (the median absolute deviation, a climb's median over the climbs, and the
   worst climb), and the climbing on an effort divided by its net gain (above 1: up and down that cancels, which is noise
   on a climb):

   | σ | spread: median, worst | as a share of the gain | climbing ÷ net gain |
   |---|---|---|---|
   | 25 m | 1.1 m, 2.9 m | 0.7 % | 1.231 |
   | 50 m | 1.1 m, 3.1 m | 0.8 % | 1.090 |
   | 100 m | 1.1 m, 4.1 m | 0.9 % | 1.038 |
   | 200 m | 1.3 m, 5.1 m | 1.1 % | 1.018 |
   | 400 m | 1.7 m, 7.5 m | 1.4 % | 1.012 |

   Consistent at every σ; the noise of the terrain falls steeply to 100 m and little after, while the worst spread grows.
   With the clip a larger σ is not needed against glitches.  `blend.rideLayers` takes `sigma` (default `sigmaM`) so that
   this can be measured again.  Originally: the confirmed climbs' gains, before-and-after lists of the climbs, plotted rides.  To help
   (the author, 2026-11-30): with one ride ticked, `nch plot activity` draws the device's altitude and the terrain's raw
   heights faint beside the ride's altitude (`LineStyle` of `plot/frames`).
5. **Text** (done with step 3, and the usage of `climbs` 2026-11-30): the top of `climbs/profile.nim` (its "barometric and clean"), the frame's summary ("from its positions,
   after cleaning"), the usage of `climbs` ("from the altitude"), NOTICE (the attribution), TODO.md, dev/HISTORY.md.

The measurements above were made with throwaway Python scripts reading `nch.db` and the tile (not kept).
