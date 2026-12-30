# Do the words match the program?

## 1. Verdict

Mostly yes. `dev/DATABASE.md` and the package documents of `view/map` and `view/plot` match the code, and `dev/PACKAGES.md` does but for one line. What went stale is in shared places that the map's commits did not open: the options in `web/webopts.nim`, comments in `registry/subject` and `web`, and the two sectors' `subject.nim`. The larger gap is that `CLAUDE.md` has no rule for the JavaScript, now about 1,370 lines of js and html.

Paths are from `/home/andrew/nimchoo/src/nimchoo/` unless they start with `tests/`, `dev/` or a top-level file. Findings are verified by reading the code unless marked otherwise.

## 2. Findings

**1. The rules are silent on JavaScript, and it shows.**
- `plots()` in `pkg/view/map/plots.js` is one function of about 415 lines. The script in `map/page.html` is about 350 lines at top level, and `controls()` in `web/controls.js` about 125.
- `tests/core/test_rules.nim` checks the 120-column limit only on lines starting with `#`. Comments over it: `page.html` 17 (longest 222), `plots.js` 13, `places.js` 13, `controls.js` 5 (longest 266), `plot/page.html` 7.
- `nimble fmt` and the hook are for Nim only. The check for comments that refer to notes or dates reads `.nim` and `.js`, not `.html` or `.css`.
- Do: add a short "javascript" section to `CLAUDE.md` (opening comment, naming, no logic at top level of a page, a size at which a function is split, one place for names shared with Nim). Extend the existing tests to `.js`, `.html` and `.css`.
- Effort: small for the rules and tests, medium to make the code follow. Sure.

**2. Help shown to a person is wrong in two places.**
- `nch map --help` describes `--worker` as "or with `--frame` the data of one frame". Map has no `--frame`; it has `--data`. The text is shared (`pkg/resource/web/webopts.nim:64`).
- `nch activities --help` says its selection is what "other commands (`climbs`, `map` ...)" use (`pkg/activity/activities/command.nim:43`). `climbs` has a selection of its own.
- The same error is in the docs: `activities/command.nim:2`, `activities/package.nim:7` ("criteria belong to this command alone", though climbs, segments and tags take criteria), `spine/selection/package.nim:3`, `view/calendar/package.nim:7`, `view/calendar/command.nim:4`.
- Do: let each view give its own words for the worker's data; correct the claim in all six places. Small. Sure.

**3. "No ids anywhere" is not what the program does.**
- `nch map --help` shows `--things N.N...`, which are activity ids. The server logs the address it was asked for (`web/handler.nim`, `conclude`), so `nch log` can show `things=12.15`.
- Do: either the rule says "except between a page and the program", or options for programs are left out of the usage and the log drops that value. I prefer hiding them: `--worker`, `--data` and `--things` are of no use to a person. Small. Sure of the facts; the choice is the author's.

**4. Facts written twice, across Nim and JavaScript and within Nim.**
- Metres in a degree: `library/geo/geo.nim:12` calls itself "the one figure", but `activities/maproutes.nim:20` has its own 111320 and `view/map/places.js:3` has 111195.
- `view/map/lines.nim:92-96` defines the names `path`, `places`, `selection`, `elapsed`. `plots.js:18` and `page.html:257,335` type them again.
- The page's text colour `#222222` is in both `page.css` and `page.nim`.
- Do: the page already receives values through its template, so pass one object of shared names and constants. About 6 literals go. Small. Sure.

**5. `makeData` in `view/map/command.nim` chooses by comparing strings.**
- It is about 70 lines, an `if` chain over names with nearly identical `makeFile` calls. This breaks "parse, don't validate".
- Do: parse `--data` into an enum or variant when options are read, then one `case` and one `makeFile`. I guess 30 lines go. Small to medium. Sure of the shape, not of the saving.

**6. Comments that describe the map as it was.**
- `nch map climbs` / `nch map segments`, both usage errors now: `activity/climbs/subject.nim:1`, `activity/segments/subject.nim:1`, `web/request.nim:41,52`, `web/launch.nim:229`.
- Frames and GeoJSON served to the page: `web/handler.nim:113`, `web/webopts.nim:57,93`, `library/args/usage.nim:3`. GeoJSON is now only for `--file`.
- `registry/subject/views.nim` and `subjects.nim:22,119` use a map as their example of a subject's view.
- `registry/subject/package.nim:20`, shown by `nch packages --points`, says a subject says "whether it is the default, and how many its selection holds". `Subject` has neither.
- `climbs/package.nim:5` says the map "only says so" when climbs are lacking. It now works them out (`upkept`).
- Do: one commit. Small. Sure.

**7. Two tests would catch most of finding 6.**
- A script of about 40 lines, looking for `module.symbol` and file names in comments that no longer exist, also found older ones:
  - `names/naming.nim:3` and `altitude/fill.nim:2` (`imported.nim`)
  - `library/ui/laidout.nim:108` (`rowAt`) and `:242,383` (`window.withCursor`)
  - `reference/names/kept.nim:51` (`namingLines`)
  - `ui/package.nim:67`, `core/markup.nim:12`, `core/tabular.nim:111`, `db/statement.nim:315`
- It gave few false positives.
- Do: make it a test, and a second one that parses every `nch ...` in backticks against the grammar of its command. The second would have caught `nch map climbs`. Medium. Sure of the first; the second is untried.

**8. A test hides an incomplete declaration.**
- `sectors/kinds.nim:38` says a kind's `tables` are read by whoever asks, naming `mapplaces.nim`. That file declares only `activity, effort, sector, sector_selection`, not `climb`, `segment` or `sector_name_number`.
- `tests/activity/activities/test_maplines.nim` ("each declares the tables it reads") adds `kinds.tables` itself, so it passes.
- No harm today: the tasks for climbs and segments also keep `sector`, so they run anyway.
- Do: declare the kinds' tables in `mapplaces.nim` and drop the addition from the test. Small. Sure.

**9. The server's replacement of an old one has no test.**
- `web/launch.nim` stops a server from another build and takes its place (`fkOlder`, `stopAndWait`, lines 110-173, 250). No test names it, and I found none for the refusal when a server of ours looks at other data. After every rebuild with a server running, the author depends on this path.
- `/changed` is tested for the activities selection. I found no test for a change to the climbs or segments selection, nor that the answer waits while an import runs.
- Do: a fake server that answers `/status` with another build. Small to medium. Sure for the server; fairly sure for the rest.

**10. Tests of what is gone.**
- `tests/view/map/test_params.nim:20` (pinning options, `--layers`, `--style`, `--tolerance`); similar in `activities/test_criteria.nim:142,179,181,341,756`, `climbs/test_params.nim:115,165`, `calendar/test_command.nim:67`; dead addresses in `test_web.nim:225` and `test_handler.nim`.
- `tests/core/test_modes.nim:24,40,165,191` keep a copy of the plot's old grammar with `--activity`.
- One test that an unknown option is refused covers the class.
- `test_page.nim` compares the libraries' hashes with a copy of themselves, and checks that some strings are in the page. Both show almost nothing.
- Do: delete; perhaps 60-100 lines (a guess). Small. Sure.

**11. `README.md`, `NOTICE` and `CLAUDE.md` in small.**
- `README.md:46`: "automatically migrates database schema". An outdated database is refused and rebuilt, and `CLAUDE.md` says "no migration".
- `NOTICE` names Leaflet but not d3 and Observable Plot, loaded from the same place (`web/libraries.cdn:16,18`). Their licence is ISC from memory; check it.
- `CLAUDE.md`: "`{.push raises: [].}` (except the two async modules)", but the test allows three, plus `registry.nim` and every `package.nim`.
- `CLAUDE.md` calls `map`, `plot` and `calendar` "things outside the database"; they are views of it.
- `CLAUDE.md` gives no size for a function. The longest in changed files are `criteriaSpec` 139 lines, `laidOut` 137, `runNch` 122.
- `dev/PACKAGES.md` speaks of the documentation site, which commit 8ed3dc56 stopped publishing.
- `picksJson` sends `start` to the page (`registry/subject/views.nim:110`) and no script reads it. `Pick.start` seems unused with it.
- Small. Sure, except where said.

**12. `dev/BUGS.md`: entries to look at (the author decides).**
- Done, or nearly:
  - "A command waits silently while another `nch` writes": for an import, commands now refuse, or wait and say so with `--wait`. Only other writers remain.
  - "`web/launch.nim` is tested only in part": the real server is now tested; what remains is finding 9.
  - In "Hand-kept copies", the part on `isOption`: it is gone.
  - The heading "Themes" is empty.
- Refer to code that is gone:
  - "The split of `sectors`" cites `sectors/mapframes.nim`; the same habit is now in `mapplaces.nim`.
  - "The four views' point types" cites `map/frames.nim`. There are three such types now, and the map's (`map/lines`) differs.
- Sizes out of date: `core/modes.nim` is 875 lines (entry says 817), `core/theme.nim` 1,322 (991), `core/inventory.nim` 239 (543). The last may mean the entry is done.
- In `dev/IDEAS.md`, "Steps" cites `activities/cadence.nim`; `undoubled` is now in `library/readings/believed.nim`.

**Speed of the tests: no finding.** In one process, on a busy machine, 2,829 tests took 85 s. 160 of them (over 0.1 s each) take two thirds of that. The slowest by suite: the map's real server 7.5 s for 12 tests, `list: the command` 6.8 s for 45, threaded import 4.7 s, importer fuzzing 4.7 s, the "unused" tool 4.4 s for one test. Each shows something real. The first candidates are "a port held by another program" (2.1 s) and "a connection reset" (1.8 s), which I guess are mostly waiting.

All tests passed except the import-order check, which I attribute to the timing module I had added to my copy.

## 3. Looked at and found good

- `dev/DATABASE.md`; the rules of package kinds in `dev/PACKAGES.md` against `core/kinds.nim`.
- Every extension point named in a comment exists.
- The `try`/`except` rule and its test agree.
- The server, detached process and `--wait` have real tests.
- `dev/HISTORY.md` records the day's removals, with what was lost by each.

## 4. Not looked at

- How the JavaScript should be tested, and whether it is correct (other reviewers).
- `nimble unused` was not run. The BUGS entries on reading numbers were only partly checked.
- Comments in packages untouched since 541f5a84 were checked by script only, not read.
- Nothing in the repository, database or cache was changed; my copy is deleted.
