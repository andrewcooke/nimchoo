# part F: the tests (status: done)

Scope: `tests/` (248 `.nim` files, 2008 `test` blocks) and `tools/testrun.nim`.  Read, not run (no build).  Method: scripts over
the tree for imports, `Globals(` constructions, suite and test names, tests with no check; reading of the guard tests; a
comparison of `src/nimchoo/packages/*` with `tests/`.

## findings (most important first)

### F1. `tests/climbs/test_gatecells.nim` is not imported by `tests/all.nim`: its two suites never run, and `testrun` counts them as run
`tests/all.nim` (no line names it; `git log -S test_gatecells -- tests/all.nim` is empty: it was never imported),
`tests/climbs/test_gatecells.nim:63,86` (suites "climbs: the cells round the gates", "climbs: the sectors a ride may have
gone over"), `tools/testrun.nim:51-61` (`suiteNames("tests")` walks every `.nim` under `tests/`, not what `all.nim` imports).
A script expanding every `import` of `all.nim` (including the `[a, b]` forms) against `find tests -name 'test_*.nim'` gives
exactly one file not imported: this one.  What it alone tests: the trigger `sector_gate_cell_made` (the cells round a
climb's two ends, widening with latitude: "the class of bug: a fixed block"), that a delete of a sector removes them, and
`sectorsThroughSql` (`climbs/work.nim:114`: the ride that passes the start cells and then the finish cells is found, the
one that goes the other way, or only the start, or elsewhere, is not).  `db/test_plans.nim:65` only prepares that sql.
The runner hides it: it takes the suite names from the files, gives them to the shard as `NAME::*`, and the binary, which
has no such suite, runs nothing; `ran == 0` fails only if *all* are missing.
Scenario: a change to the gate trigger or to the direction rule passes `nimble test`.
Fix: import it (and run it once to see it still passes: the file is from 2026-11-24/29 and may have drifted); and make
`testrun` check that every suite it assigned printed `[Suite]` (or `[OK]`/`[FAILED]` lines) in its shard's output, so a suite
that is not in the binary, or whose file is not imported, is an error.  A guard test could also compare the imports of `all.nim`
with the files on disk (CLAUDE.md says "all imported by `tests/all.nim`" and nothing checks it).  Confidence: confirmed.

### F2. "every `Globals` in a test says `offline: true`" is a rule with no guard, and about 25 constructions do not
Sites without it (a script read 14 lines of each `Globals(`): `tests/support/mapworld.nim:65` (`globalsOf`, used by the map
and calendar tests), `tests/map/test_command.nim:39`, `tests/plot/test_command.nim:19`, `tests/calendar/test_command.nim:50,155`,
`tests/activities/test_command.nim:121,205,835`, `tests/ff/test_impulses.nim:62`, `tests/user/test_command.nim:25,229`,
`tests/names/test_command.nim:100`, `tests/db/test_store.nim:311,322`, `tests/test_completion.nim:93,94`, `tests/fit/test_command.nim`
(13 times `Globals()`), `tests/climbs/test_command.nim:17-19`, `tests/core/test_registry.nim:97`, `tests/core/test_complete.nim`
(many), `tests/core/test_globals.nim`.  Those I read do not reach a download (usage errors, help, views over a local
database), so there is no leak I could show; but the only thing between them and the network is that `--offline` happens not
to matter in that code path, and `climbs`/`importer` commands (which do call `ensureTerrain`) have it only because their
helper (`support/userdata.nim:60`, `importer/test_command.nim:55`) says it.  A new test of `names`, `climbs` or `activities --name`
written with `Globals(dbPath: ...)` would try the real network and the author's cache.
Fix: one `testGlobals(db, ...)` in `tests/support/` that all use (offline true, the registry's fragments, access, extensions),
and a guard that refuses `Globals(` with `dbPath` and no `offline` (the `Globals()` empty ones for help/usage are harmless).
Confidence: confirmed (rule not enforced); the leak: plausible only.

### F3. The `src/nch.nim` head (`headSpec`, `main`, dispatch, exit codes, `--version`, `--config`, `--install-completion`, `--theme`) has no test, and `test_complete.nim` tests a hand-made copy of it
`src/nch.nim:45-100` (the real head: `--db --user --offline --theme --install-completion --version --config -h`),
`tests/core/test_complete.nim:24-31` (`headDocs()`: `--db --user --offline --shell -h`: a different list, `--shell` does not
exist any more, `--theme` is missing).  `nch.nim` is a main module so it cannot be imported; the only runs of the real binary are
`map/test_web.nim`, `fit/test_command.nim` and `util/zip/test_zipchild.nim`.  So: the options before the command, `-y`/`--no`
before the command, the exit code of an unknown command, `nch` with no arguments, `withRegistry`, `allCommands` (A3 of the fourth
review wanted it moved) are untested.  Fix: move `headSpec`, `usageText`, `withRegistry` and `main`'s dispatch into a module that a
test can import (`nimchoo/head.nim`, `nch.nim` becoming `quit main()`), test it, and make `test_complete` use the real `headSpec().docs`.
Confidence: confirmed.

### F4. The walking guard tests pass vacuously when started from another directory, and none checks that it saw any files
`tests/test_structure.nim:12`, `db/test_store.nim:401`, `core/test_spans.nim:67`, `core/test_fmt.nim:9` walk `"src"`, `"tests"`,
`"tools"` relative to the current directory; `core/test_globals.nim:45,82,100`, `core/test_backticks.nim`, `core/test_ruled.nim`,
`ui/test_units.nim` use `currentSourcePath()`.  `walkDirRec` on a missing directory yields nothing and does not raise, so
`check bad.len == 0` holds.  `fit/test_sdkcsv.nim:20` iterates `sdkPairs()` (`support/csvcompare.nim:198`, `../choochoo/data/test/`):
without the neighbouring choochoo directory the whole SDK comparison is an empty suite that passes (likewise `fit/test_decode.nim:397`,
`fit/test_tokens.nim:197`, `importer/test_extract.nim:564`, `support/fuzzfiles.nim:9`).  CLAUDE.md relies on those for "behaviour
that must match the FIT SDK".  Fix: one `support/sources.nim` (`sourceFiles(dir)` anchored at `currentSourcePath`, `doAssert` that
the root exists and the list is not empty); the same for the SDK files (a clear failure or an explicit skip with a message).  There are
now thirteen separate `walkDirRec` loops over `src`, each with its own skip list (`registry.nim`, comments cut by `##` or `#`), which is
also the missing abstraction.  Confidence: confirmed for the mechanism.

### F5. Rules in CLAUDE.md that no guard test enforces
Guards that exist: imports and `depends` (`core/test_imports`), command imports (`test_structure`), `db_connector` (`test_imports`),
tables' owners and the authorizer (`core/test_access`, `db/test_access`, `core/test_inventory`), the registry being current
(`core/test_registry`), no `stdout.say`/`echo`, no hand-written prefixes (`core/test_globals`), `fmt` with `\n` (`core/test_fmt`),
no literal style in `span` (`core/test_spans`), ruled tables (`core/test_ruled`), counts through `count()` (`ui/test_units`), options between
backticks (`core/test_backticks`), `_t`/`_at` and strict tables and foreign-key indexes (`db/test_store`, `db/test_schema`), every
fragment on disk listed (`db/test_store:399`), plain suite names (`tools/testrun`, `tests/tools/test_testrun`), every command has modes
and no two overlap (`core/test_modes:296`), `-y`/`--no` for every command by construction (`util/args/test_args:274`), every list command
ends with its count line (`ui/test_vocabulary:56`), every table that names a user is wiped (`user/test_wipe`).
No guard (each is checkable by a text or registry scan, like the ones above):
1. **tests mirror the source and are all imported by `all.nim`** (F1 is the instance).
2. **every module starts with `{.push raises: [].}`** after its imports.  Today only `util/childasync/childasync.nim`,
   `web/workers.nim` (the two documented ones) and `importer/cmdname.nim` (constants) and the `package.nim` files lack it, so a list of
   exceptions makes the guard easy.
3. **`except CatchableError`/`Exception` only at a boundary, with a comment**: there are seven sites, all commented, none checked.
4. **every module opens with `##`, and `##` documents each exported thing**: every file has the first today; exported things are not checked
   (`nimble unused` does a different job).
5. **no module-level mutable state** (a `var` at module level outside the four named places: `profiling`, `checkpointer`, `importer/pool`,
   and the tests'): only the list in CLAUDE.md.
6. **list options have a plural name, a placeholder ending in `...`, values separated by spaces** (`aList` options of every command: the data is
   in `c.args(g).options`, as `test_complete.nim:218` already walks); and "a list option is never in the address of a page".
7. **`LAT,LON` options and every distance or duration option carry a unit** (`unitfix` is tested, but not that every such option uses it).
8. **a column says its unit** beyond `_t`/`_at`: nothing checks `_m`, `_s`, `_epoch`, `_semi` (the check is on the *forbidden* endings only).
9. **fragments are never edited** (needs the previous list of hashes; with "no past to protect" it may be right to leave it).
10. **a `Globals` in a test says `offline: true`** (F2); **tests never use the real cache or `~`**: `support/env.nim` sets `NCH_CACHE`,
    but only `all.nim` and five test files import it, so a test file built by itself (the 101 stale binaries in `tests/` are from such
    builds) uses the author's cache.  `invariants.nim` reads `$HOME` on purpose (not a test).
11. **`g.say` for output in `tests/`**: not applicable.
12. **"a constant describing output has a test"**: `pipedWidth`, `calendarWidth`, `helpWidth`, `logfile.commandWidth/eventWidth` are tested;
    `ruled.minLastWidth`, `usage.minHelpWidth` only through behaviour tests.  Fine; no constant without any test found.

### F6. Tests that depend on the clock, and so can fail under load when the shards run in parallel
`tests/download/test_fetch.nim:318-372` (spinner: starts a thread drawing every 10 ms, `sleep(150)`, then `check spinnerChars().len >= 1` and
`>= 2` after `waitMs`): a shard starved for 150 ms gives no frame.  The spinner's thread writes the module-level `var written`
(`:256`, `{.cast(gcsafe).}`) which the tests read.  `:497-505`, `util/child/test_child.nim:24` (`< 5000` ms), `fit/test_profilefuzz.nim:31`
("took more than 2 s" per round: a damaged profile that is merely slow under a loaded machine is reported as a defect and a failure file is
saved).  The runner uses `3 x cores` shards, so more processes than cores run at once by design (`tools/testrun.nim:27`).
Fix: a fake clock (`newLive` already takes `now`), and let the fuzz time limit be generous or an env setting.  Confidence: plausible
(flakiness not observed; the mechanism is certain).

### F7. A package or module with no test at all, or no direct one
Packages with no `tests/<pkg>/test_*.nim`: `util/childasync` (26 lines), `util/hashing` (26), `util/lookup` (30), `util/warnings` (74), `util/profiling`
(131; it is the one with module-level state and a merge across threads).  The small ones are used by other tests; `profiling` is not.
Modules never named in a test: `altitude/ensure.nim` (`ensureTerrain`, `waitingText`, `fillingLines`: the entry the `climbs` command and the import
use; its offline/`couldNot` path, a tile that cannot be had, are covered only indirectly by `altitude/test_fill`), `web/launch.nim` (263 lines: the
server's start and stop, covered only by `map/test_web`, which needs `build/nch-test`), `web/view.nim` (`runView`),
`activities/plotframes.nim:selectedImpulses`, `db/checkpointer.nim:startCheckpointer`.  `tests/map/test_web.nim` has nine `skip()` for
`not built()`, so a run without `build/nch-test` (the debug task builds it, running the file by itself does not) reports them skipped and green.
Tools: `tools/gatecheck.nim`, `gatetruth.nim`, `look.nim`, `fuzz.nim` and the two `.js` checks have no tests (developer tools; fine, said for completeness).
By lines of tests per line of source the thinnest are `plot` (0.31), `editable` (0.36), `near` (0.42), `cache` (0.45), `tags` (0.49).

### F8. Two tests do the same check; one is narrower
`core/test_fmt.nim:6` ("no fmt string holds a backslash escape") over `src tests tools`, and `core/test_globals.nim:79` ("no fmt\"...\" holds a \\n") over `src`.
The first is a superset (any backslash, three trees), apart from cutting a trailing `##` comment, which the second does and the first does not
(a `fmt"` quoted in a doc comment with a backslash would fail the first only).  Keep one (with the comment cut).  Same family, F4's helper would be the place.
Also `tests/activities/test_table.nim:47` and `:210` are two suites with the same name ("list table: the last line"), and `"list: --invert"` is a suite name
in both `activities/test_command.nim:1014` and `activities/test_criteria.nim:622`: the runner de-duplicates names (`testrun.nim:59`) so both run in the same
shard, but a failure report names both without telling which.  Confidence: confirmed.

### F9. Smaller things
- `tests/climbs/test_criterion.nim:48` and the pool tests (`importer/test_pool.nim:137,146`) have no `check` of their own (a prepare that must not raise;
  a helper `same` that checks).  `pool.nim:137` makes a file unreadable with `setFilePermissions(f, {})`: as root that does nothing, and the test
  still passes (`same` compares thread counts with each other), so under root it tests nothing.
- `core/test_registry.nim:281` is named "defines eleven points" and holds the list of them: the name goes stale at the next point, and the list is a
  second copy of what `nch packages --points` says (one fact, one place); the part that matters is the order check below it.
- 101 compiled test binaries (`tests/**/test_*` with no `.nim`, git-ignored) are in the tree from the days of one-file builds; `tests/commands/` holds only one
  (`tests/commands/activitiescmd/test_command`): a directory to delete.  Also `tests/data/fuzz/{bits,fit,profile,zip}` and `tests/data/unused` are empty (git keeps
  none; they exist only locally).
- `fit/test_sdkcsv.nim:21` makes a test name from data (`pair.dir & "/" & pair.name`); fine (inside a plain suite) but it is the one test whose name is not a literal sentence.
- Mirroring: some files are named for a theme, not a module (`activities/test_delete`, `climbs/test_pipeline`, `climbs/test_schema`, `db/test_plans`, `db/test_orders`,
  `map/test_web`): CLAUDE.md allows "a test file may cover its neighbouring files"; no move needed, but F5.1's guard would need an explicit list of these.
- Test dirs mirror the packages (all 28 have a directory); `tests/test_completion.nim`, `test_introspect.nim`, `test_settings.nim`, `test_structure.nim` mirror `src/nimchoo/*.nim`.

## guard tests: rules covered and not covered

Covered (test): imports and `depends` rule; `depends` that is not used; only `package.nim`/`nch.nim` import a command; `db_connector` only in `db`/`core`;
tables owned and authorised; registry current, a cycle, a duplicate name, a missing dependency, a contribution to an undefined point, a fragment in
the wrong package, a package without documentation; all fragments listed; strict tables, no `_t`/`_at`, foreign keys indexed; every table that names a user
is wiped; no direct `stdout`/`stderr`/`echo`; no hand-written `note:`/`warning:`/`done:` prefixes; no `\n` in `fmt`; no literal style in `span`; ruled tables only;
no hand-written thousands commas; options between backticks in the prose; `-y`/`--no` everywhere; every command has modes, no two overlap, each option can be
given; every list command ends with the count; suite names are plain literals (`tools/testrun`); `helpWidth` only in `nch`.

Not covered: see F5, items 1 to 10: tests all imported/mirroring (F1); `push raises` in every module; `except CatchableError/Exception` only commented; `##` on every
exported symbol; no module-level `var`; plural, space-separated list options; units in every distance/duration option and in every column name (beyond the
forbidden endings); fragments never edited; `offline: true` in every test `Globals` (F2); tests never use the real cache when a file is run alone; "nimble
fmt" is only a git hook (stated in CLAUDE.md, decided 2026-11-30).

Also a bug in how the guards report: `core/test_fmt`, `test_spans`, `test_globals` print the offending lines with `echo` after `check bad.len == 0`, so the
list goes to the shard's output (shown when the shard fails) and not to the failure message; `core/test_globals` uses `checkpoint`, which is the better form.

## what holds

- The structure of the tests mirrors the packages (28 of 28 package directories have a test directory; five util micro-packages and the ones in F7 are the gaps).
- Every `suite` name is a plain literal (the runner refuses otherwise and has its own test); test names are sentences; no `test` is commented out; no `skip()` outside `map/test_web`.
- Error paths are tested widely: the fuzzers per reader (fit, profile, xlsx, zip, request, importer) with saved failures replayed, `StoreError` paths, usage errors of each
  command's `parseArgs`, refusals of `--delete`, offline errors of the fetcher, size limits of downloads (real local sockets on port 0, no outside network).
- Tests use temporary directories under `getTempDir()` and each shard has its own `TMPDIR` (`testrun.nim`), so shards cannot meet; no test reads `~` except `importer/test_paths`
  (`getHomeDir()`, comparing, not reading files); `NCH_USER` is removed and `NCH_CACHE` pointed away by `support/env.nim` for `all.nim`.
- No test that asserts nothing at all was found beyond F9's two; the 2008 tests nearly all have `check`/`expect` in their bodies (scripted).
- The guard tests that exist test themselves (`core/test_backticks:121`, `test_spans:57`, `test_imports:15-95`, `tests/tools/test_testrun`).
