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
2. Done: completion of what follows the colon of a key of `--sort`.
3. Left, in BUGS: a target's title is over all sports, its places within one.

## 3. What is given by hand, and a rebuild

Done (`dev/HISTORY.md`, "What was given by hand is kept as commands").

## 4. Design

Done, or refused (`dev/HISTORY.md`, "The design points of the review").

## 5. Documents and the repository

Done.

## 6. The rules

Decided by the author on 2026-12-26 and written in CLAUDE.md and PACKAGES.md, but for one, to do:

1. **The package documentation is copied into the registry** (over half of its lines): try reading it when compiling
   instead, and show the author before committing.

Refused: "settle a look before committing it".  Iterating on the interface, in commits, is how we work: the interface is the
most valuable part of the program, and there are no other users of the repository.
