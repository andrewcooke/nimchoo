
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

### Design (reviewed)

* The table `activity` becomes `activity_all`, with a column `retired`; `activity` becomes a view of it without the
  retired rows.  The readers in other packages are unchanged and stop seeing retired rides (the view is flattened into
  the queries: no measurable cost).
* A foreign key cannot name a view: all 10 `references activity(id)` name `activity_all`, so the first fragments of
  importer, altitude, climbs, ff, segments, tags, selection and series are squashed (a full rebuild).
* SpatiaLite's index is found by the table's name: `--from` (`activities/criteria.nim`, `boxMeetsSql`) names
  `activity_all` (with a view's name it finds nothing, silently).
* What must see retired rides reads `activity_all` with an explicit `retired = 0` or `= 1`: the searches of
  `nch activities` (`--retired`, `--unretire`), its delete, and `importer/remove.nim` (which forgets a file when no
  activity uses it: through the view it would take a retired session of the file with it), and `names/kept.nim`'s
  forgetting of names when a landmark changes.
* Data of one ride (terrain, ascent, impulses, names, readings, route) stays, out of sight behind the view.  Only work
  that spans rides is forgotten on retiring, by a trigger in the owner's own fragment (as `ff`'s
  `impulse_heart_changed`): `effort` (segments) and `climbs_done` (climbs).  Unretiring runs the upkeep tasks, as an
  import does, which work the ride out against the climbs again.
* A selection never holds retired things: retiring takes them out (a trigger in the selection's fragment; for climbs,
  the retiring itself), and `--retired` does not go with `--select`.  So no reader of a selection changes.
* The core learns views: the ownership scan (`create view`, owned by the package that makes it) and the access model
  (the authorizer reports a read of the view by its name, and of the table under it as trigger-made, so the view's name
  is what is checked), with a test that a package not depending on importer is refused `activity`.
* Tests that write `activity` (66 statements in 31 files) write `activity_all`.  `nch db` lists `activity_all`.

### Steps (each a commit, tests passing)

0. Climbs: `--duplicates`, `--retired` criteria; `ACTION` `--retire | --unretire`.  DONE (9b913d05).
1. Climbs: retiring takes a climb out of the selection; `--retired` does not go with `--select`.
2. The core learns views (ownership, access), with tests.
3. `activity_all` and the view, the squash, the foreign keys, `--from`; nothing else changes.
4. Retiring activities: the column's use, the triggers, the explicit readers, `--retired`, `ACTION`, upkeep on unretire.
5. `--duplicates` for activities (any overlap, same user) and the import's `warn` line.
6. `--distinct`, in both commands.
