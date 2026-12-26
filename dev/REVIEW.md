# The review of 2026-12-26

Five independent reviews (the recent work's correctness; its design; core, library and views; the data and the import; the
rules).  We work through this file; an item goes when it is done or refused, and the file goes when it is empty.
**[checked]**: confirmed by a run or by reading the code after the review; the rest are the reviewers' word, to be
confirmed first.  Paths are under `src/nimchoo/`, or `src/nimchoo/pkg/` for those starting with a kind of package.

## 1. Wrong numbers and lost data

1. Done: active time.
2. Done: two rides at the same second.
3. Done: renamed segments kept.
4. Done: the ride a sector was cut from.
5. Done: the impulses of retired rides.
6. Done: the same segment made by two processes.  Not looked into: `database is locked`, when several work for over 10 s.
7. Done: roads stored twice, a tag with no activity, a figure asked for too early.  Refused: a developer field is taken by
   its name (no file of the author's has one of those names).

## 2. Commands and views

1. Done: completion after a colon, ranges, units typed as printed, the log, the plot's colours, `m` in a small window, the
   cursor in a window made smaller, the calendar's day.
2. Completion offers no `best-time:TARGET` or `climb-time:CLIMB` for `--sort`, and its help calls both `PREFIX`.
3. To decide: a target's title is over all sports, its places within one.  `activity/bests/subject.nim`.

## 3. What is given by hand, and a rebuild

Done (`dev/HISTORY.md`, "What was given by hand is kept as commands").

## 4. Design

Done, or refused (`dev/HISTORY.md`, "The design points of the review").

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
