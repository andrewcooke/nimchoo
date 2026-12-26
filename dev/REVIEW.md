# The review of 2026-12-26

Five independent reviews (the recent work's correctness; its design; core, library and views; the data and the import; the
rules).  We work through this file; an item goes when it is done or refused, and the file goes when it is empty.
**[checked]**: confirmed by a run or by reading the code after the review; the rest are the reviewers' word, to be
confirmed first.  Paths are under `src/nimchoo/`, or `src/nimchoo/pkg/` for those starting with a kind of package.

## 1. Wrong numbers and lost data

1. Done: active time.
2. **Two rides whose figure starts at the same second are one row, with the wrong places** [checked, by reading].
   `standingsWhere`, `activity/ranks/ranks.nim`: compare the ride too, and order by it before the period.  Then the
   pictures must choose an effort by its ride as well as its time (`sectors/mapinset.nim`, `sectors/effortpicture.nim`).
3. **An import deletes a renamed segment whose path is no longer chosen** [checked, by reading].  `ensureSegments`,
   `activity/segments/work.nim` (`retired` is respected, `manual` is not).
4. **A sector can miss the ride it was cut from**: segment 191 lacks an effort of 1h00m23s.  `crossings`,
   `activity/sectors/match.nim`: a gate exactly on a vertex falls between two steps.
5. **A retired ride keeps its impulses when the FTHR or zones change** [checked, by reading].  The four triggers of
   `activity/ff/001-schema.sql` read the view `activity`, not `activity_all`.
6. **Several `nch` at once: the segments task fails** (`UNIQUE`, `database is locked`) [the first checked, by reading].
   Whether the path is stored must be asked inside the transaction.
7. To look into: roads of a tile stored twice by two processes (`reference/roads/roads.nim`); an orphan tag from an empty
   scope (`activity/tags/found.nim`); "none" remembered for an ascent asked for before its terrain
   (`resource/db/functions.nim`); a developer field taken by its name, whatever its unit (`format/fit/records.nim`).

## 2. Commands and views

1. **Completion stops at a colon** (`--tags bike:<Tab>`, `--sort best-time:1<Tab>`) [checked].  Bash breaks words at `:`
   too.  `completion.nim`, `normalise` in `core/complete.nim`; test with bash's own splitting.
2. **Ranges** [checked]: `0km..5km` refused; `..9999` finds nothing and `2025..9999` "is backwards"; `40~10%` refused, not
   asked about; `42~200m` read as 42m.  To decide: is `140bpm..`, as printed, accepted?
3. **The log**: lines lost or torn when a server and its workers write; after a rotation a server writes to the old file
   [checked, by reading].  One open, write and close for each line would fix both.  `core/logfile.nim`.
4. **Plot: from the seventh activity all have the first colour** [checked, by reading]; two with one label may be one line.
   `view/plot/page.html`.
5. **`m` cannot hide the map in a window too small for it** [checked, by reading].  `library/ui/pager.nim`.
6. **Making the window smaller moves the cursor off its row.**  `resized`, `library/ui/window.nim`.
7. **The calendar's day** ends an hour late where the clocks change at midnight.  `view/calendar/command.nim`.
8. To decide: a target's title is over all sports, its places within one.  `activity/bests/subject.nim`.

## 3. What is given by hand, and a rebuild

To design (the author's idea): `nch` keeps a script of `nch` commands that makes again what was given by hand, and the
commands can be repeated without harm.  The script is always run, before and after every import: nothing detects a first
load.  Now `users --edit` can be repeated; `landmarks --add` fails the second time.  Open:

* one script or two.  With one, a command about a climb or a ride that is not imported yet must not fail.  Leaving out all
  errors would hide a name mistyped, so perhaps only "not there yet" is let pass, and is told of after the import;
* written from what the database holds (each package gives the commands for its own), or a log of what was typed;
* what names a climb or a segment in it: `--edit OLD --rename NEW` cannot be repeated, as OLD is gone, and the names the
  program gives change as rides are added.  By where it starts and finishes?

## 4. Design

1. **The keys of the window are described in five places**, one a paragraph of 3,400 characters in `nch --help`.  One table
   of keys, from which the `?` box, the usage and the notes are made.
2. **The window's loop** (`browse`, 146 lines, no test): a pure step from a key to a new state, and a thin loop round it.
   Then `window.nim` (1,363 lines): the search and the status line apart.
3. **An inset is of the page or of its row**: a type that says so, for a closure, an `Option[string]` and a comparison.
   `Pictured.chosen` says two things: `shows` apart from the columns.
4. **The tables a small map reads** are typed by each caller and no test checks them (`test_read.nim` does for sections).
5. **The rides ranked in a group** are put together twice (`attemptsection.nim`, `ridesection.nim`).
6. **A subject that cannot be sorted pretends** (`bests/subject.nim`, `tags/subject.nim`): an `Option` of the sorting.
7. **A target goes from category to metres and back** (`bests/targets.nim`): a variant.
8. **"@" and "·" are written in five places and read back from text** (`core/tabular.nim`), with a second list of units.
9. **The ranking rule is in SQL and in Nim** (`counts`, for the list of climbs): measure one query for them all.
10. The variables of the environment that are read, and the list of them (`settings.nim`); `shade: ""` for none in the
    calendar; the two types called `Way`; an effort found by comparing floats.

## 5. Documents and the repository

1. **Three compiled programs are in git** [checked]: `activity/tags/found`, `activity/tags/params`,
   `spine/importer/paths`.  A fresh clone fails seven tests (in BUGS).
2. HISTORY's entries of 25 and 26 December are under "Names refactor"; comments no longer wrapped; `nch --help` says a
   ride's section shows when it began and ended; dead code (`Ride.startT`, `endT`; `tables` in `sectors/summarysection`);
   the styles listed in two places; stale entries in BUGS, and TODO.md.

## 6. The rules, for the author to decide

1. **"No permanent data"**: true of what comes from the FIT files, not of what is given by hand.  Waits for 3.
2. **PACKAGES.md rule 6** ("never edit a fragment") contradicts DATABASE.md and what we do: point to DATABASE.md.  And
   should the checksum leave out comments?
3. **"Let the database do database work"**: say that comparing geometry pair by pair was faster in Nim, and to measure.
4. **New: time a new query or a loop over rides on the real database**, and say so if it is over 0.5 s.
5. **The reasons for packages**: there is no third party, and 7 of 21 extension points have one contributor.
6. **The package documentation is copied into the registry** (894 of 1,481 lines): read it when compiling instead?
7. **`nimble unused`** before a review, not after each piece of work?
8. **BUGS** held 67 on 10 December and holds 67 now: how should it drain?
9. CLAUDE.md does not say that done entries may be removed and commits pushed without asking.

Refused: "settle a look before committing it".  Iterating on the interface, in commits, is how we work: the interface is the
most valuable part of the program, and there are no other users of the repository.
