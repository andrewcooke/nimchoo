# A text summary of an activity, and what it needs (ideas, 2026-11-30)

Not designed: the author's ideas of 2026-11-30, sorted into parts, with how they depend on each other and the questions to
settle.  Each part is designed with the author before it is built.

## The parts

### A. The selection in an order (designed with the author, 2026-12-02)

The selection was a set, shown newest first, and `--newest`/`--oldest` assumed time.  The design (built 2026-12-02):

1. **`--sort KEY...`** (a verb, so singular, as `--delete KIND...`): several keys, the first counts most.  Ties are broken
   by start, newest first, then id (climbs: by gain, then id).  Nothing is printed about the sort: the list is in that
   order.
2. **Each key has one natural direction, the better first**; no `--reverse` (easy to add later).  A missing value is last.
   * activities: `start` (newest first), `distance`, `active`, `elapsed` (the columns without their units), each the
     larger first;
   * `tag:PREFIX`: the text after `PREFIX:` of the activity's tag with that prefix, alphabetically (`tag:bike` by
     `cotic`, `tag:sport` by `cycling:road`); an activity without one is last; with several, the first alphabetically;
   * climbs: `gain`, `length`, `gradient`, `category`, `efforts` (the larger first), `name` (alphabetically); the default
     `gain`;
   * keys of other packages through an extension point (tags' `tag:` is one): later the climb of a ride (part B), a
     climb's best time (the smaller first).  Tab completion offers the keys, and `tag:` with the prefixes in use.
3. **A list prints the first at the bottom**, next to the prompt (as the newest is now); the usage says so once.
4. **The order is kept as its keys**, per user and subject (not as positions, which a retag or a rebuild would leave
   stale): `--select` stores the set and its order (the `--sort` given, else the default).  Listing the selection (no
   criteria) shows it in the stored order; anything else without `--sort` is in the default order.  `--select --also`
   stores that command's order (perhaps refused later).
5. **`--newest N`/`--oldest N` become `--first N`/`--last N`**, the ends of the order in force (with the default order,
   as now): in the steps of a search (`subject/steps.nim`), the usage of `activities` and CLAUDE.md.
6. `latest` (the activity that started last) and `previous` (the selection, if one activity) are unchanged.
7. Later: items by position (`[0]`, `[0:3]`: bash reads them as globs and zsh refuses them, so quoting or another
   syntax), `--reverse`, the order in `plot` and in the summary's paging.

Built in two steps: `--sort` and the stored order, for activities and climbs (with `tag:`); then `--first`/`--last`.

### B. Statistics of each activity

What is known of an activity in one place, each with its unit: distance, active time and total time (exist), the total
climb (from the ride's altitude, `altitude`: so it is right only since the blend), and more as wanted (average and
greatest speed, heart rate, the impulse from `ff` ...).  Questions: worked out when wanted, or stored at import (as
TODO's "the shape of an activity stored at import" proposes for other figures); if stored, by the package that knows
each figure (the altitude's for the climb, `ff`'s for the impulse), through an extension point, so that `activities`
does not need to know them all.

### C. Best times over fixed distances

The fastest stretch of each activity over 1 km, 5 km, 10 km, 50 km, ... (which distances: to choose): a window sliding
along the activity's distance, within its stretches of riding (never across a break, as climbs and efforts).  Stored per
activity, once (it needs the whole track), so that rankings are queries.

### D. Segments

Named stretches of road with best times, as Strava's.  The climbs are segments already (their efforts, `nch climbs`);
others would be made by hand (between two points, or a stretch of a ride), or found (TODO: "long climbs found whole", for
long climbs that climb detection splits).  Related TODO items: `nch climbs`: simpler, and more (best and most recent
attempts); efforts inherit their activity's tags.

### E. Rankings

For a best time (C) or an effort on a segment (D): its place all time, this year, and in the last 12 months, among the
user's own (and among everyone's, as `nch climbs --everyone` does).  Worked out when asked for, never stored (as the climbs'
ranks are).  Also **the rank it had when it happened** (the author): its place among the efforts up to its
own date, the same query with an end; not stored either, so a ride imported later, or climbs worked out again, change it
to what the data say.

### F. The summary itself (designed with the author, 2026-12-02)

**Agreed so far:**

1. **`nch summary [SUBJECT]`** (not `show`: every view shows), activities by default: the selection, in its kept order (A),
   one activity at a time.  In the terminal, with colour, bars and drawings ("text" means "not a page").
2. **A title line** from the subject, always at the top (for an activity, its describing line: date, sport, name, place).
   It is not a section, so it needs no place in an order.
3. **Sections**, contributed by the packages that know them through a point per subject (so `nch summary climbs` can come
   later): a name, and a block of styled lines whose ranks say what gives way when room is short (point 22; the levels
   first agreed here were replaced by the ranks, 2026-12-03); a section with nothing for this activity (no heart rate)
   offers nothing.  A new statistic is a new contribution: `summary` is not edited.
4. **The order is the user's**: a list of section names in the profile, then the sections it does not name, by name.  The
   one list is both the order on the screen and which win within a rank.
5. **Fitting the window** (the default): by the ranks of the lines (point 22).  Sections left out end the page in a red
   "..." with their names; no minimum height.
   The page is redrawn in place (as `ui/live` does the import's display: possible because it is never taller than the
   window; it allows animation), and laid out again when the window is resized (`SIGWINCH`: it interrupts the wait for
   a key, so no flag is kept).  We never manage scrolling.
6. **Keys**: right, space or return the next activity, left the one before, `q` quits; it stops at the ends.
7. **`--full`**, and output that is not a terminal: every line of every section, for every selected activity, printed
   once, one after another; the user scrolls back.
8. **The profile** (`user`) becomes more important: the **heart-rate zones** move there from each `ff` model (they describe
   the person, beside the FTHR; time in zones is then one fact per ride, and the models make their impulse from the user's
   zones: `ff --zones` goes, and it needs a rebuild), and the list of sections.  Both edited with `nch users --edit`.
9. Which statistics come first does not matter: sections are added as they are ready (B to E).
10. **A section is two steps**: it reads what it needs for an activity once (the slow part, from the database), then draws
    its forms for a width (pure, quick).  The view keeps what was read while the activity is shown, and asks for the forms
    again whenever the window changes, wider or narrower (a longer line can say more), as well as taller.  Speed beyond that:
    to be seen.
11. **Other selections tune what a view shows of its subject** (agreed: the author finds the line between lenses and content
    a little arbitrary, but the conclusion works): one row per selected `ff` model; every climb of the ride, the selected
    ones marked and given room first.  Goes into CLAUDE.md beside the views' rules when built.  **Replaced (the author,
    2026-12-03, with point 22's ranks):** no lenses: a selection orders what is shown and never hides a row.  Every model
    and every climb has its row; the selected rows rank with the tables (3), the others after the asides (5).
12. **What is not worked out is worked out before drawing** (climbs, impulses), with progress, through the views' `prepare`.
13. The order with no list in the profile: the order the packages are built, the more fundamental first (the ride, then
    its efforts; by name until 2026-12-03, which put the efforts first).  The title line is not one.

**The details, settled with the author (2026-12-03):**

14. **`nch users --edit`**: `--zones 68,83,94,105,121` (one value, the five upper edges in % of the FTHR: the reader and
    writer of `ff --zones`, which goes) and `--sections NAME...` (completion offers the names contributed);
    `--clear-zones` and `--clear-sections` go back to the defaults (British Cycling's zones; the sections by name), as
    `--clear-fthr` does.
15. **The heart rate's channel stays as recorded; `ff` owns what is worked out from it and the FTHR.**  The models' impulse
    and time in zones (a section `ff` contributes) both read the user's zones.  The **ceiling** (a reading above 125% of the
    FTHR is a fault of the sensor, dev/HISTORY.md 2026-11-23) becomes a constant of `ff`: not a setting (the program does
    not expose its corrections of faulty data, as the cadence's doublings), no column, no check against the zones.  Not
    in `channels`: what it gives would depend on a profile value that changes; the plot shows the readings as recorded,
    so a fault stays visible.  `ff` already works things out again when the FTHR changes; the zones join it.  Time in
    zones is worked out when shown, at first (one pass over one ride's heart rate); stored only if a measurement says so.
16. **The title line** is a field of the subject's registration (`subject/subjects.Subject`): how to describe one of its
    things in a line; `summary` asks the subject (it is not a section).
17. **Three levels** for now; the author will iterate over the details later.  (Replaced by point 22.)
18. **A section's contract** (2026-12-03): its *read* (once an activity, from the database) gives a closure holding what it
    read, typed only inside the section; called with the width (a hint), the closure gives its block (point 22; the width
    went in point 23).  What is
    shown is the section's; how and where is the view's: it chooses the lines by rank, stacks the sections, cuts a line
    wider than the window (so a section that ignores the hint cannot break the page), redraws, and handles the keys and
    the window's size.  (Built first with three forms, one a level, replacing each other; the author found a table all or
    nothing and the headline's style changing between levels, which led to point 22.)
19. **The title** is the subject's pick label (`subject.Pick`: what `nch plot activity` lists), with the sport and the
    distance added, for every view.  The picks come in the selection's kept order (part A), for every view.
20. **Keys** are read by `core/keys` (a key type: the arrows, a character, a resize; `core/ask` uses it too: in `core`
    because `ask` is).  The page is
    redrawn in place; on `q` the last page stays, the prompt below it.
21. **The first sections**: `ride` (`activities`: distance, times, speed, tags), `climbs` (`climbs`); then `impulse` and
    `zones` (`ff`); then `--sections` in the profile.
22. **A section's block, ranked by its styles** (the author, 2026-12-03, after trying the levels; marks of our own, `!`
    and `?`, and markdown or djot were weighed and set aside: the styles already mean what the ranks need, `em` what to
    read first, `hide` the bookkeeping).  A section gives one block of lines in the markup (`core/markup`), each ranked by
    what it holds:
    * **1**: a line with `<em ...>` (a headline);
    * **2**: plain text (a footnote: no style of rank);
    * **3**: a table: `<th a | b | <em c>>` (the headings) and `<tr x | y | z>` (a row), lines side by side that are
      `th`/`tr` making one table, read into cells and drawn by `core/ruled` as every table is; a `tr` with no `th` above
      it is a table without headings.  `|` divides cells only inside `th`/`tr` (`\|` is a bar).  A table ranks as a whole,
      whatever its cells hold; its headings never show alone (they and the first row are kept together), and its rows give
      way from the bottom.  `<select <tr ...>>` is a row in the selection's colour (`ruled`'s row styles).  A column whose
      cells (not the heading, an empty or `-` cell) are all numbers (a sign, digits with `,`, a decimal part; a duration;
      `2 of 31`, `2/107`: `summary/blocks.isNumber`) is right-aligned: one format a kind of value (`ui/units`) lines the
      points up, so decimals need nothing more.  The unit is in the heading (`distance/km`, `gradient/%`: the author,
      2026-12-03, for every table, with `ruled` refusing `5.5km` in a right-aligned cell), but for a duration's.  To be
      the rule of every table later (a test can compare the hand-picked columns).  Built 2026-12-03: `summary/blocks`
      reads a block, `summary/layout` places it; a table's lines are made from a list by `headingsLine` and `rowLine`
      (one list of headings, `climbHeadings`, for every table of climbs);
    * **4**: a line with `<hide ...>` (an aside); `em` wins over `hide` in a line with both.
    * (the author, 2026-12-03, after trying it) **a table is split by the selection**: only its selected rows
      (`<select <tr ...>>`) have rank 3; the others, and every row of a table with none selected, rank **5**, after the
      asides.  One table still: its rows drawn in the order written, its columns as wide as all its rows need, the
      headings with the first row placed.  Open: a table where nothing can be selected (zones, totals) would always come
      after the asides; perhaps such a table should rank as selected, or say so (an `em` heading?).  To be settled with
      a use for it.
23. **A section's forms** (2026-12-04): the width went from a section's contract, which it contradicted (for a section to
    decide by the width it would have to lay out its block, the view's work).  A section's *read* gives the forms of its
    block instead, widest first, each a list of lines (most have one; first built as closures that made a form only when
    asked, which bought nothing: the forms lay out what was read, cheaply, and the author asked for plain lists).  The
    view shows the first form whose lines, drawn whole, are as wide as the window at most (again on a resize); none
    fitting, the last, cut as before.  The efforts
    give a compact form: no headings, no lines between the columns (`<tc ...>`, `ruled`'s one exception), each number of
    a climb with its unit in its cell, right-aligned (`Farellones₃ HC 14.5km +1052m 7.2% 1h41m00s 1/11 1/9 -`; first
    joined with `/`, which the author found pointless).

    The lines are placed rank by rank, each round-robin across the sections in the user's order (one line, or a table's
    first heading and row, a section a round), a line that does not fit skipped (its section keeps its turn); what is
    placed is shown where it was written.  **Blank lines** are shown only with `--full` or when everything else fits;
    `<em >`, `<tr >` and `<hide >` (a style with nothing in it) are blank lines of ranks 1, 3 and 4, kept as their rank
    is.  Blank lines side by side are one, across sections too.  The consequence, accepted: a line is important if and only
    if it has `em` in it.

**To build, as each is ready** (which sections exist, not their order on the page):

* climbs (`climbs`), zones (from the profile, the package to decide), the impulse with fitness,
  fatigue and form (`ff`), the totals (part B; the climb could come early, from the profile of the blend).

## How they depend on each other, and an order

F needs B, C, D and E for its content, but can start with what exists (the description, distance, times, the efforts on
climbs), so a first summary does not wait for the rest.  A is needed by F's paging (the order to page in) and is useful
on its own.  C and D share the machinery of best times and ranks (E).

A suggested order, to discuss: **A** (the order, and positions; small to medium, and it settles words F will use) →
**F with what exists** (the view, the keys, the sections as an extension point) → **B** (the statistics) → **C** and **E**
(bests over distances, ranked) → **D** (segments beyond climbs).

## Questions for the design

1. The name of the view (F).
2. A: settled (above), but for positions (`[0]`), left for later.
3. B: which statistics, and stored or worked out.
4. C: which distances; for runs and walks too (other distances)?
5. D: how a segment is made by hand.
6. E: which periods (all time, this year, the last 12 months: calendar year or a year back?), and the rank at the
   time beside the rank now.  Built (2026-12-03, dev/segments.md step 2): all time, the last 12 months back from now,
   and the rank at the time beside them; no calendar year (the author: too close to the 12 months, and New Year means
   little in the southern hemisphere).
7. F: what is shown first, and how long a page may be.
