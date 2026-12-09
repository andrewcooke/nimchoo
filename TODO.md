# TODO

Open work only: when something is done, delete it here in the same commit.  Each item was checked against the code on
2026-12-09, when the old lists (this file, the six earlier reviews, the plans of the display architecture and of the
sixth review, and the design notes) were gathered into this one; the reviews and plans were then deleted (git has them).  The seventh review's findings are kept apart, in
dev/review-7.md; "(review-7 §N)" marks an item here that it also touches.  Design steps are discussed with the author
before they start.

## The work under way

* **Best times over fixed distances, with their ranks** (dev/summary.md parts C and E): cached values of one item (the
  distance), reusing `segments/ranks` if the shapes allow.  `climb-rank` (a ride's rank on a climb, as a value) waits
  until it is used.
* **`nch climbs`** (to design with the author):
  * simpler, and more: the list mixes the selected and the not-selected (the best of all attempts beside the best of the
    selected ones, a rank of the selected among all); add the best and the most recent attempts;
  * the last line with totals, as the activities' has: the mechanism is there (`climbs/report.nim` `totalsText`), but
    gain and length say `total: toNone` (`climbs/climbvalues.nim:22,35`);
  * the selection's style in the latest and rank cells, when the latest attempt is of a selected ride;
  * the activity of a climb's best effort (to select it, see it in the summary or on the map): a sort key, `--sort
    climb-time` with `--first 1`, or from `nch climbs`'s verbose rows (review-7 §1);
  * efforts inherit their activity's tags;
  * a unique index on `effort` (`segments/001-schema.sql` has only `effort_activity`): working an activity's climbs out
    again after its `climbs_done` row was deleted by hand doubled its efforts.
* **Then detected segments** (Strava's sense: the stretches many rides share), designed and built together.  Decided
  (2026-12-09): no long climbs found whole, no segments made by hand (perhaps later), so no `nch segments` while climbs
  are the only kind.

## Loose ends

* **The importer decides twice which files need work** (`importer/batch.nim:152` and `:221` repeat the same test): if
  they ever differ, a pooled import waits for ever.  Decide once per file and keep the verdict with the `Candidate`
  (review-7 §2).
* **Names checked as strings, then parsed again with `.get`**: `editable.Action.names` (`editable.nim:63`) should hold
  parsed values; `ff/command.nim:55`, `tags/params.nim:163`, `tags/command.nim:147`.
* **No typed way to read a blob**: `series/stored.nim:20-50` reads one row with two statements, the second positional;
  `altitude/stored.nim:86` too.  A `Blob` that `readCol`/`queryOne` accept (review-7 §2).
* **A frame's `summary` is a string, not a `Line`** (`map/frames.nim:46`, `calendar/frames.nim:37,43,63`), so its
  backticks show as they are.  Also check on a terminal that the strings built for the log or `ImportReport.text`
  (`importer/failure`, ...) show no backtick that should be a style.
* **Small**: `head.nim:174` names the `log` command in the dispatcher (a `logged` field on `CommandDecl`);
  `settings.nim:171` prints backticks as they are; `core/complete.nim:146`, the `grammar.isNone` branch, cannot happen.
* **Triggers are not checked by the access model** (the authorizer skips statements inside a trigger,
  `db/access.nim:66-67`).  The three today (`ff/001-schema.sql:44,66`, `segments/001-schema.sql:54`) write their own
  package's tables; nothing checks the next one.
* **Tests**: two guards for the same fmt escapes (`tests/core/test_fmt.nim:7`, `test_globals.nim:82`); suites sharing a
  name ("list: --invert" in `activities/test_criteria.nim:605` and `test_command.nim:1107`; "list table: the last line"
  twice in `test_table.nim`); old compiled test binaries and the empty `tests/commands/activitiescmd/` on this machine
  (review-7 §12).

## Independent, any time

* **The cache manifest** (from the first review): the manifest `bundle/unpack.nim` keeps for the bundled files grown
  into one for every cached file, to notice and warn of edited files, with an area per package (review-7 §9).
* **Store `max-speed`** if it is wanted often: sorting every ride by it takes 4.3 s.
* **Compact output for `nch activities` and `nch climbs`**, as `nch summary` has (`<tc ...>`: no headings, a space
  between columns), for a narrow window.
* **`--select` with nothing found empties the selection**: (a) refuse, keep the selection, say so and exit 1
  (recommended), or (b) keep it and say the selection is now empty.
* **The screen and the log, and "done"**: what a command shows and what it logs are separate calls kept in step by hand
  (`nch import`: `g.log.log`, then `g.done`); which commands end with a "done:" line is convention, and the guard test
  (`tests/library/ui/test_vocabulary.nim`) names six commands by hand.  To discuss: `g.done` logging too; which commands
  end with it; a test that finds them.
* **Plot frames name theme styles, not colours** (`activities/activityframes.nim:194-202`, `#d62728`; review-7 §8).
* **`calendar/days`** (a view's point that names activities, one contributor): either each subject's frame says which
  days to draw plain, or accept that days are days of activity.
* **Themes: the ties** (dev/themes.md): `alt` changing the background if that looks better; once `nch log theme` has
  shown which ties happen, a test that the built-in themes draw those stacks without one.
* **The summary: a table where nothing can be selected always ranks after the asides** (`summary/blocks.nim:17,127`):
  rank it as if selected, or mark it otherwise (dev/summary.md F22: "settle with a use"; `zones` is that use).
* **Right-aligned columns chosen by content in every table**, not only the summary's (`ruled` takes `right:` by hand), or
  a test that checks the hand-picked ones (dev/summary.md F22).
* **A spike in the speed at the start of an activity** (the walk of 2024-04-07): probably GPS before its fix settles.
  Look at the records, and whether the speed should drop or the plot mark the first readings (review-7 §3).
* **Steps: drop the runs at exactly 120**: on the plot of steps, contiguous readings of exactly 120 with a gap on at
  least one side look false.  Beside the undoing of cadence doublings (`activities/cadence.nim`, `undoubled`).  First look
  at examples together (review-7 §3).
* **The plot's wheel scrolls the page outside a chart**: the listener is on the panels' container
  (`plot/page.html:381`); zoom only over a chart, and keep a turn that started outside one a scroll.
* **Pace on the plot of an activity** (min/km, for runs and walks): a frame of its own, or a second scale on the speed's
  panel; say how standing still is drawn (a gap, or capped).
* **The plot and the map together**: the plot's cursor on the map (dev/plot-activity.md: `BroadcastChannel` and a frame
  with the full track and its times), or a slider of progress on the map.  To look at with the author.
* **The map: a box for each ride, as on the plot**, only the ticked rides drawn.  First tidy the plot's page (the author:
  it is ugly; its controls should float over the plot and hide or expand), so the list of rides is one piece both share.
* **A FIT file cut off at its end is imported up to where it stops**: when the damage is only at the end (a message cut
  short, nothing after it), drop it with a warning and import the rest; damage inside still fails the file.  Examples:
  `../choochoo/data/test/source/other/2018-04-15-09-18-20.fit`, `other/2018-02-24-10-04-10.fit`.
* **Editable objects, what is left** (dev/editable-objects.md): `users` (one default user, a new FTHR); filters beyond
  `--names` when wanted.

## Larger, not scheduled

* **The sections of the summary as a subject**: the user chooses which and in what order with a subject's commands
  (`nch sections ... --select`), as the models are chosen.  Until then the default order, and no scrolling.
* **A simpler `route`**: also stored as one connected line beside the multi-part one, where segmentation does not matter
  (21% of routes have several parts, and SpatiaLite's resampling returns NULL for them); and look on the map at the
  stretches the cleaning splits, which are extra parts of the route.
* **Times shown in each ride's own zone**, if wanted: the zone is stored (`activity.zone_offset_s`) and `--starts` uses
  it, but every time is shown in the computer's zone.
* **Large countries and `ensureCells`**: a batch of new cells parses the whole country file (Chile 75-140 ms a batch).
  Only matters for a large file (the US, Russia) with rides over many areas; time the largest country first.  If it
  does: split each country once into an indexed file grouped by cell (recommended), or a quadrant tree in the cache.

## Left on purpose

* **Susceptible climbs** (evidence in dev/HISTORY.md, "Gates have no direction"): of 4,493 efforts 4,411 are right
  (`tools/gatetruth.nim truth`); the rest are on 17 of 183 climbs whose gate meets the climb's own line elsewhere, where a
  direction rule is not safe.  Not worth more until someone cares about a climb; look with `nch map --frames routes
  efforts gates`.
* **The authorizer's `caller ""`** (`db/access.nim`): code outside the packages is not checked, by design.

## Ideas

* The calendar drawn with lines, as the tables are.
* The log: level filtering (`--level warn`); the `saved` word green for every use.
* The map: labels, a legend, landmarks on the map, style by property (colour by sport or year); `nch map locations` (the
  landmarks with their circles, perhaps the GeoNames features); a heat map of everything, not the selection; "all, with
  the selection marked" across the views.
* Inspecting positions on the map (dev/CLEANING.md): the time of a position on hover, or a layer of the raw positions;
  places of bad reception as a layer or a list.
* Cells: new roads (cells never visited before), explorer squares, rides grouped by the cells they share.
* `ff`: a form column; more built-in models (by sport, by decay, Edwards' TRIMP); per-sport thresholds; power estimates.
* More climb features: the elevation profile and the lead/lag comparison (as plots of the climbs subject), the near-miss
  report, `exclude`, retiring many climbs; ranks among everyone's efforts in the summary.
* The plot: daily series of the activities beyond the impulse (distance per day).
* Ordering: items by position (`[0]`, `[0:3]`), `--reverse`.
* Rides: keep a gap that was meant (a recording is cut at any break over 12 h); a name for very wide rides (over about
  500 km across: `names/lookup.nim` `maxSpanDeg`).
* Tab completion: zsh; `--edit NAME` for the other plural commands.
* For a release, if there ever is one: versions tied to releases; `nch db --drop PACKAGE` and per-package baseline
  fragments; re-working derived data by version; stable views over tables.
