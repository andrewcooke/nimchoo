# part D: activities, tags, selection, subject, editable, user, ff (status: done)

Read: every file of the seven packages, their `package.nim` documentation, dev/tags.md, dev/editable-objects.md, dev/ff.md,
CLAUDE.md's "the shape of the commands", and (for the steps) `climbs/command.nim`, `climbs/params.nim`, `climbs/found.nim`.
Nothing was built or run.

## findings (most important first)

### D1. The steps of a search are "written once (`subject/steps.nim`)", but activities, climbs and tags write them by hand; only `ff` uses the helpers
`subject/steps.nim:67-85` (`step`, `withinStep`, `alsoStep`, `selectStep`, `displayStep`) are called only by
`ff/command.nim:32-37`.  `activities/command.nim:33-51` and `climbs/command.nim:35-48` number and word the same steps in their
own text: "3. if `--within`, keep only those in the current selection", "13. if `--select`, replace the current selection
with the result", "14. display the result (selected activities are highlighted)" are `withinStep`/`selectStep`/`displayStep`
typed again (lower case, so not even the same lines as `ff`'s).  The two "a place's name" steps (activities 4-5, climbs 3-4)
are the same paragraph written twice, and the cross-references by number ("steps 3 to 11 are skipped", "the climbs of step 2
that step 5 left out") are hand-counted.  `tags/params.nim:118-136` and `tags/command.nim:20-29` have their own `--all` and
`--within` (flags with their own help) and their own numbered list.  CLAUDE.md ("written once (`subject/steps.nim`)") and
`subject/package.nim:3` say otherwise.
Scenario: a change to the wording or the order of a step (as on 2026-11-23 and 2026-11-25) has to be made in three usages;
inserting a step renumbers the "steps N to M" by hand.
Fix: the usage's list made from a list of steps (each a `Line`, the subject's own criteria between the shared ones), numbered
and cross-referenced by `subject/steps` (a step referred to by a key, not a number); the place-name steps a function of
`near` (which owns `--from`/`--near`).  Tags take `--all`/`--within` from `stepOptions` (or a subset of it).
Confidence: confirmed.

### D2. The result of the steps has three representations: a variant in activities, flat fields in climbs, the raw bag of booleans in `ff`
`subject/steps.nim:15-20` (`Steps`: `all`, `select`, `also`, `within`, four booleans), `activities/request.nim:203-226`
(`Scope`: selection / all / matching with `among` and `also`; `select` on the action), `climbs/params.nim:45-52` (`Listing`:
`select`, `among`, `also` side by side), `ff/params.nim:31-34` (`Params.steps: Steps`, the parse state itself).  `ff` then
re-derives the meaning at run time, twice: `ff/command.nim:53` `if s.meansSelection(a.names.len > 0)` and `:72` `let isSelection
= s.select or s.meansSelection(a.names.len > 0)`.  CLAUDE.md: "parse, don't validate ... no bags of booleans checked afterwards";
the modes refuse `--all --within`, but the type `ff` acts on can still say it.
Fix: `subject/steps` gives the parsed form once, e.g. `Search = object; case kind: (selection | all | found(among, also)); select:
bool` from `Steps` and "criteria given", used by activities (its `Scope` wraps it with filters and the limit), climbs and `ff`.
`meansSelection` and the `ff` recomputation go.  Confidence: confirmed.

### D3. "The impulses of the first selected model" is written three times, and the FTHR is read in two packages
`activities/plotframes.nim:27-46` (`selectedImpulses`), `ff/plotframes.nim:46-54` (`makeCurve`), `ff/calendarshades.nim:20-32`
(`makeShade`): each loads the selected models, warns "no model is selected ... (see `nch ff --select`)" (two of them, in two
wordings), raises the same sentence word for word
```
fmt"{st.userName} has no FTHR, which the impulses need (set it with `nch users --edit {st.userName} --fthr BPM`)"
```
and calls `ensureImpulses`.  The scaled curve (`Which` enum, the `case` giving `fitnessScale * fit`, `fatigueScale * fat`,
their difference) is written twice (`ff/plotframes.nim:20-35`, `ff/calendarshades.nim:12-15,38-46`), as is the list of tables
read (`ff/plotframes.nim:89-92`, `ff/calendarshades.nim:64-67`).  The FTHR query is `ff/impulses.nim:32` (`fthrOf`) and
`user/command.nim:42` (`currentFthr`), the same statement on `user_profile`, which `user` owns.
Fix: in `ff`, one `prepared(st, models): tuple[models, warnings]` (no model: a warning; no FTHR: the one error; impulses
worked out) and one `scaled(m, lumps, which, times)` with the `Which` enum and the tables list shared by the plot and the
calendar; `user/profile.fthrOf` the one reader of the FTHR.  Confidence: confirmed.

### D4. The selection's SQL is written in 13 places with no helper, and `replaceSelection` writes its own transaction
`select activity_id from activity_selection where user_id = :x` (with `:owner`, `:me`, `:alsoOwner`, `:selectedBy`, `:user`,
`:userId`): `activities/command.nim:129,148,428,460,475`, `activities/criteria.nim:708`, `activities/rows.nim:23`,
`activities/plotframes.nim:44`, `tags/found.nim:30,55`, `climbs/attempts.nim:130`, `selection/selection.nim:17,35`; and as a
join in `rows.selectionRows`, `activityframes.pickActivities`.  `selection` owns the table and offers only `selectedIds`, so
the counters load every id to count them (`activities/subject.nim:12`, `activityframes.nim:51`: `selectedIds(st).len`).
`selection/selection.nim:13-29` writes `beginWrite`/`commit`/`rollback` by hand: `store.writing` (`db/store.nim:267`) is that.
Fix: `selection.selectedSql(userId): Sql` (an `Sql` piece with its value bound) and `selectedCount(st)`; `replaceSelection` through
`st.writing`.  Confidence: confirmed.

### D5. `editable` refuses `--edit NAME` with nothing to change by hand; `users` says the same with its mode
`editable/editable.nim:282-287`:
```
if raw.given.len == 0 and raw.rename.isNone:
  return bad(~"`--edit NAME` changes the values given after it (or `--rename NEW`): none were given")
```
while `user/params.nim:110` declares the same rule in the mode, `--edit NAME ([--fthr BPM | --clear-fthr] [--rename NEW]
[--default])` (dev/parser.md: "a required part is never empty").  The editable mode is `--edit NAME [--rename NEW] [VALUES]`
(`editable.nim:256`), so the synopsis of `nch ff` says `nch ff --edit default` is valid and the parser's own messages
("closest mode") are bypassed.
Fix: `mode("--edit NAME ([--rename NEW] [VALUES])", ...)` and delete the check.  Confidence: confirmed (the rule from
dev/parser.md; that `(... [VALUES])` with a piece inside is accepted by `core/modes` is plausible, not traced).

### D6. A model's attribute has up to four names, two columns lack their unit, and the zones are written in a form they cannot be read in
`ff/calc.nim:28-35`, `ff/params.nim:155-210`, `ff/001-schema.sql`.  One fact, several names: field `fitnessDays`, option
`--fitness-decay`, heading `fitness_decay_d`, column `fitness_days`; `maxSecs` / `--max-gap` / `max_gap_s`; `zones` / `--zones`
/ `zones_%` / `zone1..zone5`; `ceiling` / `ceiling_%` / column `ceiling`.  The columns `zone1..5` and `ceiling` are
percentages of the FTHR with no unit in their name, and `impulse.value` is "per 10 seconds" (CLAUDE.md: "a column says its
unit").  `showZones` (`ff/params.nim:81-85`) writes `68/83/94/105/121`, `parseZones` reads only `68,83,94,105,121`: what the
table shows cannot be pasted back.
Fix: one name per attribute (field, option, heading and column from it: `fitness_decay_d`, `max_gap_s`, `zone1_pct`,
`ceiling_pct`), and the zones written with commas.  Rebuild: the database (a new fragment is not needed: nothing to protect).
Confidence: confirmed.

### D7. The note "starting near X, within N km" is written twice, with two number formats
`activities/command.nim:400-417` (with `radiusText`, `:67-73`, a hand-made "drop `.0`") and `climbs/found.nim:109-110`
(`{km:g}`).  `radiusText` repeats `ui/units.plainNumber`; neither says the radius in the unit it was typed in (`--radius
500m` is said "within 0.5km").
Fix: one `near.noteLine(kind, point, said, radius)` using the `ui` writer of distances; `radiusText` goes.  Confidence:
confirmed.

### D8. Sentinels where the rules want an `Option` or a variant
* `"none"` in `--names`/`--starts` is a string kept to the end and compared when the SQL is built
  (`activities/criteria.nim:610`: `if t.toLowerAscii == "none"`), while `latest`/`previous` are parsed into `refers` when read
  (`takeReferent`, `:84`).  A `Listed.none: bool` (or a variant of the value) set by `takeTexts`.
* `rowColumns` turns null into `-1` and `''` (`activities/rows.nim:21,30`) which `readRows` turns back into `Option` for the
  distance and into `""` for the place and name, in a query that already reads `Option[float]` for the start; `ListRow.place`
  and `.name` are "" for none.  Read them as `Option` directly.
* `Resolution.notes: seq[string]`, "" lines not said (`activities/criterion.nim:20-21`, filtered at `command.nim:362`).
* `user/params.nim:73` `Raw.name, rename: string` with "" for "not given" (`raw.rename.len > 0`, `:180`).
Confidence: confirmed.

### D9. Names validated as strings are parsed again with `.get`
`ff/command.nim:45-47` (`parsePattern(n).pattern.get  # (checked by the parse)`): `editable.Action.names` is `seq[string]`,
"each valid" (`editable.nim:76`), because `actionOf` validates with `patternProblem` and throws the result away.
`tags/params.nim:167` `parseTag($raw.names[0]).tag.get` and `tags/command.nim:130` `parsePattern($p.action.new).pattern.get`
convert one type to the other through text.  Not a crash today; a Defect the moment a check and a parse disagree.
Fix: `Kind[T]` parses (`parseName`, `parsePattern` returning the value or the problem) and `Action` holds the parsed values
(generic in their types, or `TagPattern` since models use tag patterns); `TagPattern` gets `func toTag(p): Option[Tag]` (none if
it has `*`), which also expresses the "one whole tag" rule of `--rename`.  Confidence: confirmed.

### D10. `tags --rename` refused at its question exits 1 saying nothing
`tags/command.nim:110-118`: after `ask(...)` returns no, `return exitFailure` with no line, while every refused delete says
"nothing deleted" (`core/ask.askDelete`).  (The default yes, `[Yn]`, is as dev/tags.md decided.)
Fix: a `refused(g, "nothing renamed")` beside `askDelete` in `core/ask`, so every refusal ends the same way.
Confidence: confirmed.

### D11. Stale text and dead code
* `ff/curve.nim:7-8`: "The scale is an option of the command" (the scales are the model's since 2026-11-23) and "hours are those
  of the clock in UTC" (no hours since the per-stretch impulse); `secondsPerHour*` (`:17`) is used by nothing (its last user,
  `hourEnds`, went after `nimble unused`).
* `ff/impulses.nim:4`: "worked out only when wanted (by `nch ff`)": `nch ff` never works them out; the views do
  (`ensureImpulses` from the plot's and the calendar's frames).
* `subject/steps.nim:23` `Words.command` is never read.
* `tags/tag.nim:96` `addTags(st: Store, ...)` is used only by tests.
* Printing with `&` in files that import `strformat` (CLAUDE.md, "printing uses `std/strformat`"): `activities/command.nim:375,396`
  (`"previous: " & ...`, `"latest: " & ...`), `:134-136` (`... & $n & ...`); `user/command.nim:114,119-120,125,132,135`
  (`"made the user " & n.name`, `what & " from " & st.path`, `"deleted " & what`).
* The count of activities by sport, most first then by name, is written twice: `activities/deleterun.nim:40-54` (`sportsOf`) and
  `activities/table.nim:153-171` (`footerDetail`).
* `activities/command.nim:525-573`: `run` never closes its session (`tags`, `ff`, `users` do, with `finally`/`defer`); the
  destructor closes it, so this is consistency only.
Confidence: confirmed.

## the fourth review's open findings

* D1 to D10, D12: gone (`users --edit` in one transaction; landmarks through `askDelete`; units; rename warns as delete does;
  `listDone` everywhere; "none" in the footer; `Request`/`Scope` in place of `Criteria`; `nan`/`inf`; `geo/box`; `ListRow.user`;
  `Option` for the user).
* D13: mostly gone; still open: `user/wipe.nim` holds `describe` and `findUser` and its name says neither.
* D11 (`names/landmarks.landmarkAt`, a Nim loop over every landmark per activity and per climb): still open
  (`names/landmarks.nim:82-89`; outside my part this time).

## what holds

* `matchSql` is still the one place the criteria become SQL; every value is bound by name, and `Resolved` filters keep
  `latest`/`previous` out of it.  The order of the steps in the code (previous, `--within`, places tried one at a time,
  the filters without `latest`, `latest`, the rest, `--invert`, the limit, `--also`, delete/rename and stop, `--select`, shown)
  matches CLAUDE.md for activities, and climbs follows the same order for what it has.
* Every command of the part parses through `parseModes` with a `finish` on the mode found; the combinations CLAUDE.md
  forbids (`--delete` with `--also`/`--select`, `--within` with `--also`, `--all` with filters) are refused by the modes,
  not by hand (apart from D5).
* Tags: one reader of a tag and of a pattern (`tags/tag.nim`), folding for matching, every change in one statement or one
  transaction; the sport is read only through `tags/sport`.
* `ff`: the impulse arithmetic is pure and documented; edits that change the impulse delete it, a changed FTHR deletes it by
  trigger; every write is in `writing`.
* `user`: `users --edit` checks before writing and writes in one transaction; `setDefaultUser` nests by savepoint; deleting is
  by cascade, said through `user/has`.
* `subject/views`: choosing the subject and frames, the usage's table and the empty-selection warning are written once and
  used by every view.
