
# TODO

this is for tracking short-term related issues only.

longer term tasks go in dev/IDEAS.md or dev/BUGS.md.




## Duplicate activities: retire, `--duplicates`, `--distinct` (plan, to review)

The P1 "duplicates are found by the file's hash only" (dev/BUGS.md).  Climbs are done (step 0 below); activities are
to match them.

### Decisions (the author's)

* The same ride twice (a trivially changed file, a fixed file, a friend's ride imported as one's own) is imported, and
  warned of: one line in `warn` at the end of `nch import`, not folded into the advisories.
* Two activities of the same user are duplicates if they overlap in time at all.
* `--duplicates` and `--retired` are criteria like any other, in `nch activities` and `nch climbs`.  A retired thing is
  left out of every search unless `--retired` is given (then only retired ones); a selection may hold retired ones.
* One synopsis line acts on what a search finds: `[CRITERIA [--within] | --all ...] ACTION`, `ACTION` being
  `--delete | --retire | --unretire | --distinct` (climbs: `--retire | --unretire | --distinct`; they are deleted only
  all together).  Only `--delete` asks first.
* `--distinct` marks the things found as not duplicates of each other (two people's rides, a ride and a run at once).
* Retiring an activity, not deleting it, so that the import does not bring it back (deleting forgets the file).
* Everything here is lost on a rebuild, as landmarks and FTHR are.

### Design (to review)

* The table `activity` becomes `activity_all` (the importer's fragments squashed, so it is created under that name:
  no rename of a SpatiaLite geometry table), with a column `retired`.  `activity` becomes a view: `activity_all`
  without the retired rows.  The 43 queries that read `activity` are unchanged and stop seeing retired rides.  The 5
  writes (all in the importer) and the 10 foreign keys use `activity_all`.
* Data derived from an activity by an upkeep task (terrain, ascent, impulses, efforts, climbs looked at, names) is
  forgotten when it is retired: each package that owns such a table adds, in its own fragment, a trigger on
  `activity_all` (`after update of retired ... when new.retired = 1`) that deletes its rows, as `ff`'s
  `impulse_heart_changed` does for a change of FTHR.  The tasks' "what is lacking" queries read `activity` (the view),
  so nothing is worked out for a retired ride; unretired, it is lacking again and the tasks work it out.
* Data from the file (readings, route, breaks, tags) stays, out of sight behind the view, for an unretire.
* The core learns views: the registry's ownership scan (`core/ownership.nim`, `create table` only today) and the
  access model (`core/access.nim`).

### Steps (each a commit, tests passing)

0. Climbs: `--duplicates`, `--retired` criteria; `ACTION` `--retire | --unretire`.  DONE (9b913d05).
1. The core learns views (ownership, access), with tests.
2. The importer: `activity_all` and the view, squashed; nothing else changes.
3. Retiring activities: the column, a trigger in each deriving package, `--retired`, `ACTION`.
4. `--duplicates` for activities (any overlap, same user) and the import's `warn` line.
5. `--distinct`, in both commands.
