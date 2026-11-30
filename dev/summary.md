# A text summary of an activity, and what it needs (ideas, 2026-11-30)

Not designed: the author's ideas of 2026-11-30, sorted into parts, with how they depend on each other and the questions to
settle.  Each part is designed with the author before it is built.

## The parts

### A. The selection in an order, and items by position

Now the selection is a set, shown newest first, and some criteria assume time (`latest`, `previous`, `--newest`,
`--oldest`).  Wanted:

* an explicit **sort** of what is listed and selected (by time, distance, climb, a best time ...), which the selection
  keeps, so that "the first" means the first in that order;
* items **by position**: the author's notes (`dev/small-fixes.md`) like `[0]`, `[-1]`, `[0:3]`, in place of `latest`
  (which would be `[0]` of the selection sorted newest first);
* words that **assume less about time**: `--newest`/`--oldest` become the ends of whatever order is in force
  (`first`/`last`, `top`/`bottom`, ... still to choose: the notes list the candidates).

This touches the steps of a search (`subject/steps.nim`, written once for activities and climbs), `near` (`--from
latest`), the ranges (`latest~10%`) and the usage of `activities`.  The parser's redesign (TODO, "modes") is separate,
but would make it easier to say which words go with which mode.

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
2. A: the words for position and order; whether `[0]` is typed (shells read `[` and `]`: quoting needed?); whether a
   sort is kept with the selection or given each time.
3. B: which statistics, and stored or worked out.
4. C: which distances; for runs and walks too (other distances)?
5. D: how a segment is made by hand.
6. E: which periods (all time, this year, the last 12 months: calendar year or a year back?), and the rank at the
   time beside the rank now.
7. F: what is shown first, and how long a page may be.
