# Fitness and fatigue: the rework (design note, started 2026-11-23)

The decision D5 of `dev/display-arch/plan.md` (step 7, "FF statistics"), and the author's list for the `ff` rework.  What is
decided is marked so; the rest is open.

## What the author wants (2026-11-23)

* Models with different parameters (done), and a model given as an existing one plus only the parameters that change.
* Some models built in.
* The training impulse worked out **for each activity**.
* Fitness and fatigue worked out accurately (below), unless the difference from what is done now is really small.
* Much more display: the impulse in the calendar; better plots.

## Decided

* **The model is the subject** (2026-11-23; of the three placings considered: FF as frames of the activities subject, the
  model as the subject, FF as a subject of its own).  The user selects models; the views show their curves (`plot`,
  `calendar`).
* **Fitness and fatigue never depend on the activity selection.**  A model may say which activities count, by tags
  (`sport:cycling*`: all cycling, nothing else), never by a choice of particular activities: its tag patterns are one of
  its parameters (an editable object, TODO 17).
* **`nch ff` manages the models** (2026-11-23): the plural command of the model, the subject (list, add, edit, delete,
  select), is `nch ff`, not `nch models`; the chart that `nch ff` draws now moves to `nch plot`.  **Built** in step 2 as
  `nch models` (the author, 2026-11-23: renamed `nch ff` in step 3, when the chart had left it: done), with `default` edited and
  deleted like any model (the author, 2026-11-23: a rebuild makes it again) and the chart keeping `--model NAME` until step 3.
* **A models selection, kept per user**, as the activities' and the climbs' (`--select`, `--also`, `--within`, the same
  steps), which the views show (a view's page is live and takes no list in its address, so it shows a kept selection).
  **Unlike those, models are there from the start and selected**: the built-in models exist, and a new user has them
  selected.
* **A model's parameters** (2026-11-23): `gamma`, `zero`, `one`, `max-gap`, `zones`, `fitness-decay`, `fatigue-decay`,
  and **its tag patterns** (which activities count), a parameter like the others.
* **A model is made from a base, by copying** (2026-11-23): `nch ff --add cycling:hard --base default --gamma 2.5` fills in
  every parameter from the base, then those given, and stores the model complete; it keeps no tie to its base (a later
  change of the base changes nothing else).  A model can be edited (an editable object): its stored impulses are then
  dropped and worked out again, as when the FTHR changes.  Rejected for now: a live link to the base (cycles, deleting a
  base in use, impulses worked out again down the chain, a listing that says which values are inherited).
* **Built in: `default` only, for now** (2026-11-23): the original's (British Cycling's zones, `((zone - 1) / 5)^2`, a gap
  over 60 s counts as nothing, 42 and 7 days), counting every activity.  The author will try others once it runs (as the
  themes were tried); considered: by sport (`cycling`, `running`, by tags), by decay times, by formula (Edwards' TRIMP is
  `gamma 1`, zero `0`).
* **`plot`, the third view** (2026-11-23), built as `map` and `calendar` are: `nch plot [SUBJECT]` draws series over time on
  a live page, the frames being series contributed by the packages that manage the subject; `--file` writes one CSV a frame
  (as `map --file` writes GeoJSON), replacing `ff --file` (`ff --stdout` goes); the page draws with Observable Plot (as
  `ff`'s does now).  The models subject is called **`ff`** in the views (`nch plot ff`; on the calendar, as built, a shade
  instead: `nch calendar --shade fitness`): the name of the
  command that manages it, as for activities and climbs.  It contributes fitness and fatigue (and form) for each selected
  model; the activities subject contributes its own series (impulse per day first; others later, such as distances).  E7
  (the dispatch that `map` and `ff` each write by hand) goes with it.  **Built** (2026-11-23): the author's choices then
  were the activities' impulse by the first selected model, the curves drawn at the day-ends and either side of each
  impulse, a generic drawing (lines or bars, a panel a frame), the latest values said by `nch plot ff --file`, and
  `--after`/`--before` in the page's address.
* **The calendar** (2026-11-23, as the author sees it now; may change once it can be seen): the text of a cell is always
  the date, and its foreground says the activities as now (selected, not selected, none): always there, not a frame.
  **The background is the main indicator**: one frame, chosen (the activities' impulse; a selected model's fitness,
  fatigue or form), its value a colour from the theme's scale (between a theme's `hot` and `cold`, interpolated in HSV, as `tools/look.nim` shows them: not in the program yet), and it varies across
  the cell: in colour a cell is 3 columns (the date's two digits and a space; the brackets are only the mark without
  colour), so 3 samples a day, every 8 hours (2 if the space stays plain).
  Several things at once in a cell: no idea yet, not now.  Open: which model's frame when several are selected; a legend.
  **Built** (2026-11-23, step 4, with the author): `nch calendar [SUBJECT] --shade NAME` (the subject's days in the
  foreground as before; the shades `fitness`, `fatigue`, `form` of the first selected model and `impulse` of the selected
  activities, contributed to `calendar/shades`); the colour is exact, a style `NAME,FRACTION` (the author's idea) that
  only the theme's drawing resolves, by the stops `NAME-0` ... `NAME-1` (any between: `NAME-0.5`) or `default-0` ... `default-1`, so every function
  on lines passes it through; scaled from the lowest value shown to the highest, a legend line saying what and how much;
  a curve at the end of each third of a day, the impulse the whole day; `--detail N` (1 months with marks, 2 the range,
  3 to now; default 3 for a curve, else 1) in place of `-v` and the planned `--full`.
* **The scales are the model's** (2026-11-23): in the model this comes from (Banister's) performance, which is what form
  stands for, is `k1 * fitness - k2 * fatigue`, the weights being parameters of the model as the decay times are.  So
  `fitness-scale` (k1, default 1) and `fatigue-scale` (k2, default 5, the original's) move from the chart into the model;
  form = `fitness-scale * fitness - fatigue-scale * fatigue`; the plot draws fitness and fatigue scaled, so that form is
  their difference.  A model's parameters are then: `gamma` (2), `zero` (1), `one` (6), `max-gap` (60s), `zones` (68, 83,
  94, 105, 121: British Cycling's, % of the FTHR), `fitness-decay` (42d), `fatigue-decay` (7d), `fitness-scale` (1),
  `fatigue-scale` (5), and its tag patterns (none: all the activities).  Since 2026-12-03 the zones are the user's, not a
  model's (`nch users --edit NAME --zones`: they describe the person, beside the FTHR, and time in zones is one fact per
  ride; dev/summary.md, F 8 and 15).  Added 2026-11-23 (the author's ride of 2022-05-17,
  whose strap read 242 to 245 bpm for three hours): `ceiling` (125% of the FTHR), above which a reading is a fault of the
  sensor and is ignored, a gap in the heart rate; since 2026-12-03 a constant (`calc.ceilingPct`), not a setting: the program
  does not expose its corrections of faulty data (dev/summary.md, F 15).
* **The frames of the `ff` subject are fitness, fatigue and form**, each drawn for every selected model: in `plot` the
  frames ticked times the models selected (two models, fitness and form: four lines); in the calendar the background is
  one frame of one model (with several selected, which one is the open point below; the first selected, said in the
  legend, is the simplest).
* **No grid, so no `--hourly`** (2026-11-23): the plot uses the day-ends, finer on its page.  `--model` goes (the models
  selection); `--after`/`--before` stay, on `plot`; `--utc` goes (days are the user's timezone's everywhere).
* **Models are chosen by name** (2026-11-23): a model's name is written as a tag is (letters, digits, `-`, `_`, `:`, a
  structure such as `cycling:hard` by convention) and matched as tags are (case and accents aside, `*` for anything), so
  views and commands select models with patterns of names.  The names are not tags: nothing connects a model called
  `cycling` with the tag `sport:cycling`.
* **The impulse is the activity's**, and follows the activity selection: impulse per day is a calendar frame of the
  activities subject; it can be a column of their lists.

## How it was worked out before step 1, and the question

* The impulse was kept by the clock hour (UTC): each hour a ride covers gets the impulse of its readings in that hour (table
  `impulse`).  The curves stepped by the hour, `y[h] = y[h-1] * exp(-1h/tau) + x[h]`, each hour's impulse a lump at its end;
  days are read off the hourly series.
* Proposed then: one impulse per activity, as a delta at one moment of it; measured below, and decided per stretch.

## Measured (2026-11-23, `tools/ffcompare.nim`, deleted with step 1 (in git): the author's 997 rides with heart rate, 3,830 day-ends, default model)

Against the impulse worked out by the minute (as good as exact), the largest and the mean difference of each day-end's value
(fatigue averages 311 and peaks at 1,523; fitness averages 1,886 and peaks at 4,063):

| method | fatigue: largest | fatigue: mean | fitness: largest | fitness: mean |
|---|---|---|---|---|
| by the hour (now) | 4.4 (0.29%) | 0.91 | 2.0 (0.05%) | 0.92 |
| one impulse an activity, at its start | 313 (21%) | 4.0 | 339 (8%) | 4.1 |
| one an activity, in its middle | 325 (21%) | 0.41 | 346 (9%) | 0.36 |
| one an activity, at its end | 21 (1.4%) | 3.5 | 22 (0.6%) | 3.5 |
| one an activity, at its centre (impulse-weighted) | 26 (1.7%) | 0.037 | 28 (0.7%) | 0.032 |
| **one a stretch of riding (`segment`), at its centre** | **0.10 (0.01%)** | **0.022** | **0.04 (0.00%)** | **0.017** |

The worst cases of one impulse an activity all come from one file (`2026-01-08-tyo.fit`: 25 minutes on 8 January, then 45
hours of nothing, then the ride on the 10th: TODO); a stretch is split where the riding stops, so it has none of them.
None of the author's rides is under way at midnight.

**Decided** (2026-11-23): the impulse is kept **per stretch**, at its impulse-weighted centre; an activity's impulse is the
sum of its stretches'; fitness and fatigue are exact sums of decaying lumps, at whatever times are wanted, on no grid; the
hourly table `impulse` goes.  **Built** (2026-11-23: dev/HISTORY.md, "The impulse per stretch").

## Open

* Power estimates are a separate matter (where tags come in too, by the author: not FF).
