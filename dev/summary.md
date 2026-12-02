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
others would be made by hand (between two points, or a stretch of a ride), or found (TODO: "the `sectors` package", for
long climbs that climb detection splits).  Related TODO items: `nch climbs`: simpler, and more (best and most recent
attempts); efforts inherit their activity's tags.

### E. Rankings

For a best time (C) or an effort on a segment (D): its place all time, this year, and in the last 12 months, among the
user's own (and among everyone's, as `nch climbs --everyone` does).  Worked out when asked for, never stored (as the climbs'
ranks are).  Also **the rank it had when it happened** (the author): its place among the efforts up to its
own date, the same query with an end; not stored either, so a ride imported later, or climbs worked out again, change it
to what the data say.

### F. The summary itself

A view of one activity as text: what it is (`describe.nim`'s line), its statistics (B), its best times with their ranks
(C, E), its efforts on segments and climbs with theirs (D, E).  With several activities selected it shows one at a time,
and a key moves through them: space or return the next, the arrows back and forward (in the order of A).

* **The name.**  "activity" would be the natural one, but it is everywhere already (the subject `activity`, the command
  `activities`).  The author leans to `summary`.  Others to weigh: `report`, `card`, `look`.  It is a view of a subject (as
  `map`, `plot`, `calendar`), so `nch summary [SUBJECT]` (default: activities), and a later `nch summary climbs` would be
  one climb's page.
* **The terminal.**  Moving with keys is new for nch: a full-screen display (the alternate screen, keys read raw, the page
  drawn again for the terminal's width), and when not on a terminal, every page printed one after another.
* **What each package adds**: the summary is made of sections contributed by the packages that know them (an extension
  point, as the frames of the other views), so that adding a statistic or a kind of best adds a section without editing
  the view.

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
   time beside the rank now.
7. F: what is shown first, and how long a page may be.
