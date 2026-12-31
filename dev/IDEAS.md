
# ideas

* **`nch climbs`** (to design with the author):

  * efforts inherit their activity's tags;

* **Detected segments** (Strava's sense: the stretches many rides
  share), designed and built together.  Decided: no long
  climbs found whole, no segments made by hand (perhaps later).

## Independent, any time

* **The cache manifest**: the manifest
  `cache/unpack.nim` keeps for the bundled files grown into one for
  every cached file, to notice and warn of edited files, with an area
  per package.

* **Store `max-speed`** if it is wanted often: sorting every ride by
    it takes 4.3 s.

* **Compact output for `nch activities` and `nch climbs`**, as the
  summary has (`<tc ...>`: no headings, a space between columns), for
  a narrow window.

* **The screen and the log, and "done"**: what a command shows and
  what it logs are separate calls kept in step by hand (`nch import`:
  `g.log.log`, then `g.done`); which commands end with a "done:" line
  is convention, and the guard test
  (`tests/library/ui/test_vocabulary.nim`) names six commands by hand.
  To discuss: `g.done` logging too; which commands end with it; a test
  that finds them.

* **`calendar/days`** (a view's point that names activities, one
  contributor): either each subject's frame says which days to draw
  plain, or accept that days are days of activity.

* **The calendar in the window?** (open question): every other result
  is shown in the scrolling window when it does not fit, but the
  calendar is a grid of days, not a table, so what stays put (the
  headings, the first column) does not apply.  The same window,
  another kind, or none (printed whole, as now).

* **Themes: the ties**: `alt` changing the background
  if that looks better; once `nch log theme` has shown which ties
  happen, a test that the built-in themes draw those stacks without
  one.

* **Styles that mean something without colour**: with no colour
  (piped, or a theme of the terminal's text only) only `code` is
  marked (backticks); every other style vanishes, and what it said
  with it.  Example: `nch cache` will show the person's own files in
  `em`, which says nothing without colour.  Perhaps a theme could say
  how a style is drawn without colour (a mark, a bracket, a suffix),
  so that a meaning-carrying style survives.

* **A spike in the speed at the start of an activity** (the walk of
  2024-04-07): probably GPS before its fix settles.  Look at the
  records, and whether the speed should drop or the plot mark the
  first readings.
  
* **Steps: drop the runs at exactly 120**: on the plot of steps,
  contiguous readings of exactly 120 with a gap on at least one side
  look false.  Beside the undoing of cadence doublings
  (`activities/cadence.nim`, `undoubled`).  First look at examples
  together.

* **The plot's wheel scrolls the page outside a chart**: the listener
  is on the panels' container (`plot/page.html:381`); zoom only over a
  chart, and keep a turn that started outside one a scroll.
  
* **Pace on the plot of an activity** (min/km, for runs and walks): a
  frame of its own, or a second scale on the speed's panel; say how
  standing still is drawn (a gap, or capped).
  
* **An animated route on the map**: a mark that moves along it, so
  that the direction, and a road ridden twice, can be seen.  The
  example is the segment "Autopista Vespucio Oriente₁" (48km): it is
  two laps of a loop of 25km, one drawn over the other, so it looks
  wrong.  (The mouse along a plot moves a disc on the map, by hand.)

* **Play the rides on the map**: small buttons in the box at the top
  left, beside the position (play or pause, back to the start, and a
  slider for the speed), that move the cursor through the plots from
  left to right.  What matters is the map: the discs move as if all
  the rides were taking place at the same time.  (The cursor and the
  discs already move together, by hand.  They keep time with each other
  when the plots are along the time, `x`; along the distance they
  would move side by side.)

* **Reset the zoom of `nch map`**: show all of the ticked rides again,
  in the part of the map that the lists and plots leave.  A key (`z`,
  in the `?` box) and a small button under the map's `+` and `-`.
  What is compared or applied stays.  (`see`, in `map.js`, does it
  already when no route is in sight.)

* **Search in the lists of `nch map`**: find something by its name in
  the list that is open (the activities, the climbs or the segments),
  as in the window of `nch`.

* **Detect laps**: a route laps where it comes back to a place heading
  the same way (heading the other way, it is out and back).  Tried
  with a script on the segments, a point every 50m, matched within 30m
  and at least 500m further on: 48% of "Autopista Vespucio Oriente₁"
  is ridden again the same way, a lap of 25.1km; the next has 7%, and
  the rest under 5%.  Not tried on whole rides, whose GPS is messier.
  For: "2 laps of 25km" beside a segment or a ride; the laps of a ride
  compared; perhaps a segment that laps cut to one lap, so that each
  lap is an effort.

* **A FIT file cut off at its end is imported up to where it stops**:
  when the damage is only at the end (a message cut short, nothing
  after it), drop it with a warning and import the rest; damage inside
  still fails the file.  Examples:
  `../choochoo/data/test/source/other/2018-04-15-09-18-20.fit`,
  `other/2018-02-24-10-04-10.fit`.
  
## Larger

* **A faster import with threads or processes**: `nch import -j N`
  already reads and decodes the files on several threads, but the
  database is written by one, and the work after the files are read
  (terrain, ascent, names, climbs) runs on one thread.  Measure first
  where the time goes on a full rebuild, then share out what
  dominates: work per activity is independent, so it can be worked
  out in parallel and written by the one writer.

* **The sections of the summary as a subject**: the user chooses which
  and in what order with a subject's commands (`nch sections
  ... --select`), as the models are chosen.  Until then the default
  order.

* **A simpler `route`**: also stored as one connected line beside the
  multi-part one, where segmentation does not matter (21% of routes
  have several parts, and SpatiaLite's resampling returns NULL for
  them); and look on the map at the stretches the cleaning splits,
  which are extra parts of the route.
  
* **Times shown in each ride's own zone**, if wanted: the zone is
  stored (`activity.zone_offset_s`) and `--starts` uses it, but every
  time is shown in the computer's zone.
  
* **Large countries and `ensureCells`**: a batch of new cells parses
  the whole country file (Chile 75-140 ms a batch).  Only matters for
  a large file (the US, Russia) with rides over many areas; time the
  largest country first.  If it does: split each country once into an
  indexed file grouped by cell (recommended), or a quadrant tree in
  the cache.

## Left on purpose

* **Susceptible climbs** (evidence in dev/HISTORY.md, "Gates have no
  direction"): of 4,493 efforts 4,411 are right; the rest are on 17 of
  183 climbs whose gate meets the climb's own line elsewhere, where a
  direction rule is not safe.  Not worth more until someone cares about
  a climb; look with `nch map`, the climb ticked and applied.
  
* **The authorizer's `caller ""`** (`db/access.nim`): code outside the
    packages is not checked, by design.

## More Ideas

* The calendar drawn with lines, as the tables are.

* The log: level filtering (`--level warn`); the `saved` word green
  for every use.

* The map: landmarks on it, with their circles; a heat map, thought out
  again (the old one is in git, `activities/map-heat.js`); "all, with
  the selection marked" across the views.

* Inspecting positions on the map: the time of a
  position on hover, or a layer of the raw positions; places of bad
  reception as a layer or a list.
  
* Cells: new roads (cells never visited before), explorer squares,
  rides grouped by the cells they share.

* `ff`: a form column; more built-in models (by sport, by decay,
  Edwards' TRIMP); per-sport thresholds; power estimates.

* **Heart rate that climbs falsely on descents** (to revisit when
  looking at `ff`; what to do about it is open).  On 2017-12-08 it
  climbed 8 times, once from 116 to 198, while freewheeling fast, and
  fell on braking or pedalling: the strap, not the heart.  2017-12-05
  and 2017-12-20 have it less, and of 148 rides of 2025 and 2026
  without a cadence sensor one is doubtful (2026-07-29, 127 to 161).
  The spike rule (`readings/believed`: 30 bpm from the median of the
  15 s either side) misses it, as it climbs over a minute.  It is
  found as a climb of 30 bpm or more to 130 or more, at over 25 km/h
  with the cadence 0; downhill in place of the cadence finds the same
  rides, but also some that may be real.  It gives 2017-12-08 an
  impulse of 290 in place of about 252: fatigue 4% too high that day,
  fitness 1%.  Ways: leave it; a rule; or ignoring the heart rate of
  a stretch given by hand.

* More climb features: the elevation profile and the lead/lag
  comparison (as plots of the climbs subject), the near-miss report,
  `exclude`, retiring many climbs; ranks among everyone's efforts in
  the summary.
  
* The plot: daily series of the activities beyond the impulse
  (distance per day).

* Ordering: items by position (`[0]`, `[0:3]`), `--reverse`.

* Rides: keep a gap that was meant (a recording is cut at any break
  over 12 h); a name for very wide rides (over about 500 km across:
  `names/lookup.nim` `maxSpanDeg`).
  
* Tab completion: zsh; `--edit NAME` for the other plural commands.

* For a release, if there ever is one: versions tied to releases; `nch
  db --drop PACKAGE` and per-package baseline fragments; re-working
  derived data by version; stable views over tables.

* Change nch --config to nch config?  And allow setting a theme?

* think this may already be mentioned, but just in case - a unified
  interface to process output (is this used by anything other than
  import now? - i suspect it might be triggered by deleting data and
  the associated rebuilding).

* Update the FIT profile (`src/nimchoo/pkg/format/fit/Profile.xlsx`)
  to the current SDK.  The embedded one is the old copy from choochoo,
  kept to ease checking against it.  It lacks newer names: Bluetooth
  sensors have no `ble_device_type`, so the sensor tags miss them, and
  products it does not know show as a number (`unit:garmin-2503`,
  which a newer profile may name).  Check that the tests against the
  SDK's CSVs still pass, and the licence of the new SDK.

* Callbacks to the summary provide a float value that is the position
  in the page (0 at top, 1 at bottom) and we set values in existing
  packages to get the layout we want.

* nch cache downloads (for example) takes a -l flag that sorts by file
  size (largest first)

* **A tiny picture of the route on a ride's page**, in braille, north
  up, 5 rows by up to 25 columns (tried on 13 rides, 2026-12-24: the
  shape is still recognisable, and the same route looks the same):

                  ⡏⠉<⠳⢤⣀⣠⣖⡆
                  ⢧   ⢠⣴⠞⠉
                 ⣠⠏ ⣰⠋⠉
        ⣤⡀   ⡼⠙⠒⠒⠓⠒⠚⠁
        ⠁⠙⠲⢤⠴⠛

  * the start: its character's dots in red (a style of the theme); an
    `x` or a disc hides some of the route.

  * the direction: one of `< > ^ v` in place of a character of the
    route, in another colour.  Tried: the first character after the
    start (and not beside it) that was only ridden one way, where the
    road goes straight through, level or upright, with no other part of
    the route next to it.  An out-and-back ride then has none, rightly;
    without "straight through" it was put at the turning point.  Still
    to do: choose the best place rather than demand a perfect one (the
    loop of 2025-04-17 has none), and nearer the start.
