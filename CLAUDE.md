
# nimchoo

this project is a reworking of choochoo (which can usually be found in
the choochoo directory parallel to this one).  what i want to do is:

* simplify choochoo hugely.  instead of a monolithic web service it
  will be a collection of lightweight tools.

* simplify the database schema (now i understand postgres better)

* simplify how data are displayed.

* move from python to a more modern, more powerful language (with an
  emphasis on functional programming).

* extend tests.

* use ai for development.

## where things are

* the top level has only what has to be there: `src/`, `tests/`, `tools/` (developer tools), `dev/` (the notes: `dev/HISTORY.md`,
  `dev/REVIEW.md`, `dev/PACKAGES.md`, `dev/CLEANING.md`, `dev/NAMING.md` (naming rides after their climbs: tried and reverted, read it before trying again), `dev/editable-objects.md` (one shared piece for the named things made by hand: the design, 2026-11-22), `dev/tags.md` (tags, and the selection's explicit operations: the design, 2026-11-22), `dev/ff.md` (the rework of fitness and fatigue: the design, begun 2026-11-23), `dev/plot-activity.md` (a plot of one activity's channels: the design, 2026-11-25), `dev/terrain.md` (a ride's altitude, the device's and a terrain model's blended: the design, 2026-11-28), `dev/parser.md` (the command line's modes declared as the synopsis's lines: the design, 2026-11-30), `dev/themes.md` (themes: rules that nest, and values worked out from others: the design, 2026-12-04), `dev/values.md` (what a package offers the commands that list: values, by subject; the design, 2026-12-06), and `dev/display-arch/`: the design of the display and the plan of its migration, `plan.md`), `README.md`, `TODO.md`, `NOTICE`, `CLAUDE.md` (and `AGENTS.md`, a link to
  it), `nimchoo.nimble`, `config.nims`, `.github/`, `.claude/`.  git-ignored output: `nch` (the program, `nimble prod`), `build/`
  (`build/nch-test`, the test build), `.fuzz/` (the fuzzers' binaries and corpus), `doc/` (`nimble docs`).
* the built-in FIT profile is `src/nimchoo/pkg/format/fit/Profile.xlsx` (embedded into the program).

## TODO.md, dev/HISTORY.md, dev/REVIEW.md

* TODO.md holds **open work only**.  when something is done, delete it from TODO.md in the same commit.
* dev/HISTORY.md holds finished tasks and the reasoning behind decisions (TODO.md until 2026-11-08).  read it for *why*
  something was decided; its names of commands and files are those of their time, so it is not current guidance.
* dev/REVIEW.md is the sixth review (2026-12-06: the package structure; its notes, and the plan for the next
  iteration, `plan.md`, are in `dev/review-6/`) on top; the fifth (2026-11-30: the whole system after the parser's modes;
  the readers' findings in detail are `dev/review-5/part-a.md` to `part-f.md`, part f the tests) is its appendix E, the fourth (2026-11-20: after the consistency
  pass, `dev/review-4/`) is its appendix D, the third (2026-11-11: spatial data as cells) appendix C,
  the second (2026-11-09: fuzzing, the access model, commands in their packages, tools) appendix B and the first
  (2026-11-08) appendix A.

## rules

a few rules to guide behavior:

* i will generally discuss a change before implementing it.  don't
  switch from discussion to implementation without my approval.

* while this account has sudo privileges you MUST NOT use sudo
  yourself.  instead, ask me to execute commands that require sudo
  access.

* we are working on a newly installed VM so common commands may be
  missing.  ask me if you want me to install anything.

## language choice

i would like to try using nim and have installed the compiler etc.

## general structure

nimchoo is a set of **packages**, so that the system can be extended with new fit-related functionality by adding a
package without editing the others (the design and its reasons: dev/PACKAGES.md).  **what a package is for, what it owns and
its rules are in the `##` comment at the top of its `package.nim`** (not here): read it before working on a package, with
`nch packages NAME` or on the documentation site (`nimble docs`, published by github pages).  `nch packages` is the program
describing itself (packages, `--points`, `--point POINT` (each contribution and the file and line where it is made), `--graph`; `nch db` shows the tables, `nch --config` the settings in force); use it to see how things fit.

* a package is a directory under `src/nimchoo/pkg/` that contains a `package.nim`; its **name is its directory's
  name** (unique; compared as nim compares names); each sits directly under the directory of its pgkind (`pkg/library/zip/`).  `package.nim`
  starts with its documentation (a `##` comment: the first line is a summary of up to 100 characters; the registry
  generator refuses a package without one and says what to write) and has one constant, `package`, of type `Package`:
  `depends`, `fragments`, `commands`, `defines` (its extension points, each with its ptkind, the kind of point it is: presentation, pipeline, variant or reach-up, and a summary) and `contributes`.
* **a package's pgkind** (package kind) is the directory it sits in: library, resource, format, spine, reference,
  registry, activity or view (`pkg/view/map/`; `core/kinds.nim` says what each is, and an extension point's ptkind:
  presentation, pipeline, variant or reach-up; the design and the rules of the low pgkinds: dev/PACKAGES.md, "Pgkinds and
  ptkinds").  the generator refuses a package anywhere else, and a test checks the claim against what the package does.
* `core/` is not a package: `errors`, `ids`, the `Package`, `CommandDecl` and `Fragment` types, `theme.nim` (what a theme says: `Globals` carries the one in force), `kinds.nim` (the pgkinds and the ptkinds), `Globals` and the exit
  codes, the log, `ownership.nim`, `registry.nim` (the dependency order), `inventory.nim` (what `nch packages` shows),
  `optdoc.nim` (`OptDoc`, what an option is), `ruled.nim` (every table: lines between the columns, a rule under the headings; a test refuses columns lined up any other way; the one exception is a compact table, no headings and a space between its columns, for a form of a summary's section that must fit a narrow window: decided 2026-12-04), `line.nim` (the styled line, and the style names the program uses), `markup.nim` (`~"..."`: styled text written as markup, read when compiled), `ask.nim` (the one question every confirmation is, with `-y`, and how a refusal ends), `keys.nim` (a key from the terminal, raw: the arrows, a resize), `modes.nim` (a command's modes: the lines of its synopsis, read once, dev/parser.md), `unitfix.nim` (a bare number's unit, confirmed) and `complete.nim` (what tab completion offers, from the options' descriptions).
* **the registry**: `nimble registry` (run first by the other tasks) writes `src/nimchoo/registry.nim` from the packages
  found, in dependency order, with their documentation; it is checked in, and a test fails if it is stale.  a cycle, a
  missing dependency, a package or command name used twice, or a contribution to a point nobody defines stops the build.
* **imports** (`tests/core/test_imports.nim`): a file imports only its own package, `core`, standard and third-party
  libraries, and the packages in its `depends`; `depends` must also name the packages whose **tables** it reads in SQL.
  **a package's pgkind limits what it may depend on** (`core/kinds.pgUses`: a library only libraries, a resource no data,
  a view only libraries, resources and `subject`; `user` is context, open to all but the libraries), checked by the same test.
  only a `package.nim` imports a package's `command.nim`; its other files are libraries for the packages that depend on it.
  `db_connector` is imported by `db` (and `core/fragment.nim`) only.
* **tables** belong to the package whose fragments make them.  a package may write only its own tables and read those
  of its `depends` and of `db`; **enforced** by SQLite's authorizer when a statement is prepared (a `StoreError` names the
  package, the table and the sql).  a table is written by its owner's functions, so a command calls those.  the `db`
  package's documentation has the rest: fragments, **never edit a fragment that any database has had** (add a numbered
  file), squashing, `Sql`, the access model.
* **commands are in their packages**: a package may provide a command, in its `command.nim` (`run`, its options, its
  output; `params.nim` beside it), declared in `commands:` of its `package.nim` with a `commandName` constant; `head.nim` (what `nch` does with its command line)
  builds the usage from the registry.  a command declares its arguments (`args:`, its options and its positional, from the same spec that parses them:
  tab completion reads them); `nch` itself provides `packages` (`introspect.nim`) and `--install-completion` (`completion.nim`), which need the
  whole registry.  a **plural** command goes with the package that owns its type; a **singular** one
  is a package of its own unless it is plainly one package's interface.  **no command hides a cycle**: when a command
  would need a package above its own, that package defines an extension point and the higher one contributes to it.
* **extension points** (`core/extension.nim`) are for exactly that, and each package documents the ones it defines
  (`nch packages --points` lists them all with their contributors; `--point POINT` says where each contribution is made).  a command reads them with
  `g.extensions.get(point)` (it cannot import the registry).
* **tests mirror the packages**: `tests/<pgkind>/<package>/test_*.nim` (`tests/core/` mirrors `core/`), all imported by
  `tests/all.nim`; when a package moves, its tests move with it.
* per-second data is stored per activity, as arrays; other data refers to it by time (never by array index), and the
  arrays are never changed once written (an alternative needs a reason).
* **adding a package**: make the directory, its `package.nim` (the `##` documentation, then `depends`), the files and
  tests; run `nimble registry`; if it adds tables, their fragments in `fragments:` (the package must depend on the
  packages whose tables they refer to: the build checks); if it is a command, `commands:` and a `commandName` constant.

## the shape of the commands (decided 2026-11-05)

* **a type that lives in the database has a plural command that manages the collection** (`activities`, `climbs`,
  `users`, `ff` (the models), `landmarks`, `tags`): `TYPE [which ones] [action]`, with `--add NAME`, `--edit NAME ...`, `--delete NAME`
  (`ff`, the models, the first editable type, and `landmarks`, `dev/editable-objects.md`: `--add NAME [--base NAME]` (landmarks: no base, and
  where from), `--edit NAME [--rename NEW]`, and `--delete` of what `--names PATTERN...` lists; the built-in `default` model is selected for every user, and is otherwise like the others).
  every `--delete` asks first (`core/ask`: the question says what would go, `[yN]`, one key; **`-y`** answers yes and **`--no`** no, accepted by every command; with no terminal and neither the answer is no, so a script never deletes by accident; a refusal says "nothing deleted" and exits 1 (`askDelete`, the one confirmation); there is no `-f` and no countdown).  a named type takes a
  NAME; activities, which are too many to name, take criteria or the selection.
* **the selection** is what the commands that work on activities use by default (see `selection`).  **`--all` means
  everything, not just the selection**, wherever the default is the selection.  a selection belongs to one user.  **what
  a search lists is found in steps, written in the author's words in the usage of `activities`** (decided 2026-11-23,
  `dev/tags.md`): all; `previous` (the selection, if one activity); `--within`: only the selection; a place's name (in
  `--from`, `--near`) listed as the places it may mean (whole name, word, part; each the likeliest first), and for each in
  turn until one leaves something (decided 2026-11-25): the filters that do not use `latest`; `latest` (the most recent
  remaining); the filters that use it; then `--invert` (those of the step before
  the filters that they left out); `--first`/`--last` (the ends of the order: `--sort`, else the newest first); `--also`: the selection added; `--delete` (and stop:
  not with `--also` or `--select`); `--select`: the selection replaced; shown in the order of `--sort KEY...` (each key the better first, the first printed last, next to the prompt; `--select` keeps the order with the selection, as its keys; `subject/sort.nim`, dev/summary.md part A).  with no criteria the steps are skipped and
  the selection is listed; `--all` is the criterion that keeps everything.  `--select` always
  means "what is listed is the selection now"; `--within` and `--also` are modifiers (alone, they show without keeping).
  the same for every command with a selection (activities, climbs), written once (`subject/steps.nim`).
* **a view shows a subject** (`display-arch`, dev/display-arch/): `map [SUBJECT]` draws the frames that the packages managing the subject
  contribute (`map/frames`), chosen on its page (the browser remembers them; `--frames` says which files `--file` makes), `plot [SUBJECT]` draws the
  series over time that they contribute (`plot/frames`: `nch plot ff`, the fitness, fatigue and form of the selected models; `nch plot activity`, the altitude and channels of the selected rides, ticked on the page and overlaid from their starts, against time or distance), and `calendar [SUBJECT]` marks the days its frame gives (`calendar/frames`, one per
  subject), `--shade NAME` colouring the background by a value over time (`calendar/shades`: fitness, fatigue, form,
  impulse; the theme's scale, its stops `NAME+0` ... `NAME+1`, else `0` ... `1`) and `--detail N` saying which months; the subjects are a registry (`subject/subjects`); each view names its default (`defaultSubject` of its command: plot, `activity`; map, calendar and summary, `activities`).  a view is **live**: made
  again from the data as they are on every request; the page is the default and `--file` writes the files only (the web
  options are done once for every view: `web/view`).  `summary [SUBJECT]` is the view in the terminal: the selected things
  one at a time, in the selection's order (the keys move), each with the sections the packages contribute
  (`summary/sections`: a section reads once a thing, then gives a block of lines in the markup, ranked by their styles,
  tables in `<th ...>`/`<tr ...>` (or compact, `<tc ...>`), `<fill>` where the page widens a line to the window (a table's gaps have it), in one or more forms, widest first; the view shows the first form
  that fits the window's width and places what fits of it, rank by rank round the sections: dev/summary.md, F 22 and 23).
* **commands about things outside the database are singular**: `map`, `plot`, `calendar`, `summary`, `fit`, `log`, `cache`, `db`; and `import`,
  which reads files into it.
* nothing is kept for backward compatibility: there is one user.

## choosing resources and libraries: take the time (decided 2026-11-06)

the author is slower than the assistant and does not follow all of its work, so a workaround can go unnoticed
(the GeoNames country outlines were "invalid" for GEOS, so point-in-polygon was written by hand in nim, and only
later did a better data source turn up).  the rule:

* it is fine to spend extra time finding a good resource (a data source, a library, a format).  this is a personal
  project, not a commercial one, and there is no time pressure.
* **having to work round errors in other people's work is a negative.**  if a data source or a library has
  problems (invalid data, wrong answers, a missing feature), do not quietly build a workaround: **stop and tell the
  author**, and look at the alternatives together.  say what is wrong, what the workaround would be, and what the
  alternatives are.
* prefer resources with clean licences (public domain over attribution), small size, and that let the work be done in
  the database (sql, spatialite) rather than in hand-written code.

## no past to protect: choose what is better, not what is the same (the author, 2026-11-06, said again, firmly)

there are no users, no deployments and no permanent data.  the database is rebuilt from the fit files at will; the
cache can be deleted; nothing outside the author's machine depends on anything here.  so:

* **"it keeps the results the same / closest to what we have" is not a reason, for or against.**  never offer it as a
  justification.  decide by which option is *better*: more correct, simpler, faster, clearer, better looking.  results
  that change because something was improved are the point, not a cost.
* **do not keep things for compatibility**: no aliases, no migration of old stored forms, no "unless it breaks X" for
  anything that exists only on the author's machine.  rebuild instead.
* what is still worth saying about a change: *what* will be different, and *how to rebuild*.  say that in a line; do not
  weigh it.
* when there is no ground truth for "better" (a detection setting, say), say so, and propose how to judge: look at
  examples together, compare against what the old choochoo did, measure.

## working practice (decided 2026-11-08, after the review)

* the author is exact about what is seen (output, behaviour, limits); how the code does it is for you to choose,
  with the whole program in mind.  at a design point, offer two or three options and a recommendation rather
  than one design.
* when a feature fits badly on what exists, say so and propose changing what exists (within the package rules)
  rather than working round it.
* **when you change a function, reread all of it (and what it calls) against these rules**, not only the lines you
  wrote, and say what you find, even when it is not yours to fix now (decided 2026-11-23: a calendar's label was written
  by hand beside the constant for its width, and shading was added to the same loop without seeing it).
* **a step is done when**: its tests pass (with a test for the class of bug, where there is one); what refers to
  it is updated (help text, CLAUDE.md, TODO.md: grep the names you changed); the code it made dead is deleted.
* a claim that something is faster, smaller or better comes with a measurement, or with before-and-after
  examples where there is no ground truth.
* suggest a whole-system review at milestones (every several features, before a squash), in a fresh session:
  each step can be right while the whole drifts.

## guidelines for writing code (from the review of 2026-11-08)

* **one fact, one place.**  a list of names, options, kinds or help texts is written once and everything
  else is made from it (a table indexed by an enum, generated usage).  never keep two lists in step by hand.
* **parse, don't validate.**  input (the command line, rows from the database, files) is turned into a type
  that can only hold valid values (variant objects, enums, distinct types, `Option`).  no bags of booleans
  checked afterwards.  **one meaning, one representation**: no "" or -1 standing for "none" or "ok" beside an `Option`
  that could say it (decided again 2026-11-25: a value that is an answer of its own is fine, as '' for a climb's name
  means "looked, and nothing to call it" where null means "not looked at yet").
* **a constant that describes output (a width, a count, a position) has a test that checks the output against it**,
  so that code which writes the shape by hand fails the test the moment the two disagree.
* **a missing abstraction is the bug.**  when fixing a bug, ask what class it belongs to and fix the class (one
  loader, one helper, one table), with a test that would catch the next instance.
* **packages declare what they use.**  a package imports only its declared dependencies (checked by a test);
  shared code is a package of its own, not part of the module that needed it first.
* **a column says its unit**: a word and its unit (`distance_m`, `elapsed_s`, `radius_m`); an instant, Unix seconds, ends in
  `_epoch` (`start_epoch`); an offset or a duration in `_s`; an encoded value says its encoding (`values_f64`, `heights_dm`).  a test
  refuses a column ending in `_t` or `_at` (decided 2026-11-25).
* **let the database do database work.**  values are bound, never put into sql text; rows are read into typed
  tuples or objects; filtering, joining, ranking and spatial search are sql, not loops in nim.
  values are given by **name**: `db.scalar(int, "select count(*) from climb where gain_m > :gain", gain = 100.0)`.  a `?` is
  a compile error, and so are a `:name` with no value and a value with no `:name` (checked when the text is a
  literal; at run time otherwise).  a query built from pieces is an `Sql` (`pkg/resource/db/sqltext.nim`: text with `:names`,
  values by name, pieces joined with `&`), so that no value can fall out of step.  the prepared statements that are
  run many times (`prepareStmt`, the importer's inserts) bind by position: they are for loops over thousands of rows.
* **a failure is never stored as a result**: raise, or warn and leave the work undone.
* **delete dead code and stale docs in the same commit** that makes them dead.  the compiler does not warn of an exported symbol that nothing
  uses: `nimble unused` (`tools/unused.nim`, about 3 minutes, not part of `nimble test`) lists those, and those used only in
  their own module or only by tests.

## conventions

(moved from the old TODO.md on 2026-11-08 and corrected by hand.)

### error handling

four kinds of things go wrong, and each has one mechanism:

1. **bugs are Defects.**  a violated precondition or a "can't happen" case uses `doAssert`/`raiseAssert` (or the
   built-in bounds checks).  never caught, never turned into a warning.  a table lookup that must succeed uses
   `must`/`mustMut` (`pkg/library/lookup`), which asserts instead of raising `KeyError`.
2. **input we cannot use is an exception**: a corrupt FIT file, a bad profile, a file that is not an xlsx.  all are
   subtypes of `NchError` (`core/errors.nim`), raised with the `raiseFit` / `raiseProfile` / ... helpers and listed in
   `{.raises.}`.  corrupt input must never reach a Defect (the fuzz tests check this for FIT files, zip files and workbooks).
3. **ordinary absence is an `Option`**.  no sentinel values.
4. **oddities we can recover from are warnings**, collected (`pkg/library/warnings`, each with a `WarningKind`), never
   logged or printed by library code.

* `try` only at boundaries: the commands, and where a third-party or `std` call is wrapped into one of our errors.
  never `except CatchableError`/`Exception` (except at the top of a thread or server loop, said so in a comment; and round
  a third-party call declared to raise anything, `std/httpclient`: `except CatchableError` for its failures, then
  `except Exception` as a bug, `raiseAssert`, so that a Defect still stops the program: decided 2026-12-01, B7).  a guard
  test lists the places (`tests/core/test_excepts.nim`).
* every module starts with `{.push raises: [].}` after its imports, so a proc raises nothing unless it says so.
  (the exceptions are the two async modules, `childasync.nim` and `pkg/resource/web/workers.nim`: async code is not `raises: []`.)
* **commands** (`core/globals.nim`): `run(globals, args): int` is `{.raises: [].}`; 0 for success, 1 when the work
  failed (one line on stderr, no trace), 2 for a usage error.

### style

* Nim 2.2 or later; the standard library first.  third-party: zippy (inflate), db_connector, checksums; C:
  SQLite, with SpatiaLite loaded as an extension.  compiler-checked is better than convention (`raises`, `case`
  over enums with no `else`, distinct types).
* formatted with `nph` (`nimble fmt`; nothing formats files as they are edited, so run it before committing: a git hook, `.githooks/pre-commit`, refuses to commit unformatted files (`nimble test` does not check: decided 2026-11-30, to keep the test loop quick): switch it on once per clone with `git config core.hooksPath .githooks`).  every module opens with a `##` comment saying what it is for, and `##` documents each
  exported thing (not the borrowed operators of a distinct type).  comments say *why*, not what the next line does, and only where the code cannot say it and it matters (a measurement, a decision, a trap): **rewrite the code to be clear before adding a comment** (the author, 2026-12-02); history belongs in dev/HISTORY.md.
* `camelCase` for procs, variables, fields and constants; `PascalCase` for types; lower-case one-word module
  names.  enum members carry a short tag of their type (`wkDataSize`, `vkInt`).
* export with `*` only what other modules need.  the imports at the top of a module are in one order, put there by
  `nimble fmt` (`tools/importorder.nim`, before nph; a test checks every file): `std/` as one bracketed list, third-party,
  `core`, the packages by pgkind (the lowest first) and name, the rest of the project, the module's own package; a bracket
  for each directory, its names sorted; a module renamed with `as` on a line of its own; `export` last.  an import whose
  place matters carries a comment and stays where it is, with those above it (`tests/all.nim` imports `support/env`
  first).  paths are relative inside `src/`, `nimchoo/...` in tests.
* `func` for pure functions, `proc` for anything with effects.  results are returned, not written to out
  parameters (except `var` collectors and iterators).  plain value objects; kinds are variant objects.  `let` by
  default.  no module-level mutable state (exceptions today: `pkg/library/profiling`, the stop flag of `pkg/resource/db/checkpointer.nim`, an atomic, the channels and the settings of the workers in `pkg/spine/importer/pool.nim`: Nim's `Channel` must be global, and the authorizer's thread variables in `pkg/resource/db/access.nim`, which SQLite's callback reads; `tests/core/test_rules.nim` holds the list).
* templates only where a proc cannot do it; no macros unless they remove real repetition.
* **options that take a list** (decided 2026-11-12): the option has a **plural** name (`--tags`, `--names`, `--starts`, `--paths`,
  `--climbs`, `--frames`; an action keeps its name: `--delete KIND...` of `cache`, `--add TAG...` of `tags`; a test checks them all), its values are **separated by
  spaces** (`--names 'El Toyo' Farellones 123`: a text with spaces is quoted, a comma is part of a value), and its placeholder
  is the item and an ellipsis (`--tags TAG...`); a list option is never in the address of a page.  a **position** is one point, always **`LAT,LON`**
  in that order (`--from`, `--near`, `--at`), as it is shown (`geo/position`: one reader, one writer); **`--from` is where a
  thing starts and `--near` is where its route or line passes** (activities, climbs: decided 2026-11-18; `nch landmarks
  --near` searches for places near a point); each also takes a place's name: the places it may mean (your landmarks,
  then the names loaded; those with the name, then with it as a word of theirs, then with it in theirs; each the
  likeliest first: `names/places.nim`), the first the search finds something near, and says which and the others.  `--from`, `--near` and `--radius` of
  activities and climbs are written once (the `near` package: reading, help, defaults 10km and 1km); `--radius` goes with them
  (on its own it is `--from latest` for activities), and `landmarks --near` and `--at` read a point and a place's name with the same `near.parseSpot`.  **no ids anywhere** (the
  author, 2026-12-08): an id is internal, never typed (a number in `--names` or `--climbs` is text) nor shown (a test refuses
  one in a `fmt` or `~` text); a ride is named by what is shown of it, "Place / Name", which `--names` searches.
  **`--starts TIME...`** is when a ride started (decided 2026-12-07, `ui/clockspans.nim`, which `nch plot --days` reads too): a time written to a precision
  is the whole of it (`2025`, `2025-11`, `2025-11-03`, `2025-11-03T09:30`), a time of day alone is on any day, `a..b`
  runs from the start of `a` to the end of `b`; read on the computer's clock, with a warning when the zones the rides
  were in would choose others (`activity.zone_offset_s`: the zone of the places near the start, from GeoNames, and the
  IANA rules of the system, `zoneinfo`; else `file_offset_s`, the file's).  **a range is `a..b`** (`40km..`, `..1h50m`), in
  every option: `-` is in a date.
* **options describe themselves** (`args`: every option carries its names, value placeholder and help, which the compiler requires), and the option list of a command's usage is made from the descriptions, in the order the synopsis writes them (a piece's options together under its name: `usage.listed`) (`args/usage.nim`, wrapped to the terminal's width, `ui/live.helpWidth`: 120 when piped), so it cannot differ from what the parser accepts.  every command declares its **modes**, what may be given together, as the lines of its synopsis (`--edit NAME (--rename NEW | --auto)`: dev/parser.md, `core/modes`); the synopsis, tab completion and a page's address are made from them, and `parseModes` finds the mode and hands it to the command's `finish`.  a command's `parseArgs` gives a `Parsed[T]`: valid parameters (a variant on the action: a combination that means nothing cannot be represented), help asked for, or a problem.
* **a line a person reads is written as markup, `~"..."`** (`~"climb {id} has {n} efforts"`, `~"{x:.1f}km"`: the same
  braces and formats as `fmt`, checked when compiled, and styles; decided 2026-11-09 for `fmt`, 2026-12-03 for `~`, the
  author: "my original expectation was that ~ would replace fmt").  **a sentence or a list is never made as a string and
  then put in a line**: what goes into `{...}` is plain text, so styles in it are lost (a list of names that are typed is
  `codeList`, each in `code`; a line is joined from lines).  a test refuses `plain(fmt` and `span(fmt`.  **`fmt` stays
  for the text of one value** (`km()`, `duration()`, `dateText()`: one value, one style), **for messages**, which are
  strings and one colour (failures, warnings, the question of `askDelete`, an exception's text: backticks round what is
  typed), **for the log, and for text that is not for the terminal** (files, paths, names, keys).  `&` stays for
  joining pieces that are actually built up (a list of parts, a path, a loop).  sql text is not printed: use an `Sql`
  (above).

### output

* how numbers, intervals and styles are written is in the `ui` package's documentation.  a table column of numbers carries its unit
  in its heading after a slash (`distance/km`, `gain/m`, `gradient/%`), and its cells are bare numbers (`ruled` refuses a
  right-aligned cell like `5.5km`); durations (`4h41m`) and sizes (`12.3MB`) keep theirs, which vary from row to row.  **every distance and duration in input carries its unit** (`3km`, `500m`; `90s`, `2h30m`, `42d`: read by
  `ui/units.parseDistance` and `parseTimeSpan`, finite and above zero, lower case); `m` is metres in a distance and minutes in a
  duration, the option's kind says which.  **a unit the program fills in is always confirmed** (decided 2026-11-22): a bare number is the
  fourth outcome of `parseArgs` (`pkUnit`, with the corrected arguments) and `core/unitfix.unitRetry` asks `did you mean ... [Yn]`
  (one key; not on a terminal it prints the corrected line and exits 2); how a unit is filled in only decides what is suggested
  (`withUnit` with the option's default unit: km for a ride's distance, h for `--active` (a value's range: its quantity's,
  `ui/quantity.fill`), m for a landmark's `--size`, s for `--max-gap`, d for the decays; in a range `ui/ranges.fillUnits`: a spread takes the centre's unit or the one below it if its number
  is larger, `a..b` borrows the other side's, none given: the default).  a range with every unit written goes through.
* **everything a person reads is in the theme** (decided 2026-11-18): a command writes with `g.say(osOut, text)` (plain
  text, in the theme's base), `g.show(osOut, line)` (a `Line` of styled spans) and `failure(g, ...)`; styled text
  in the code is `~"<good imported> {n} files, see `nch log`"` (`core/markup`: markup read when compiled, backticks are
  `<code ...>`, a style the built-in theme lacks is a compile error; a style can be a value, `<{leImported} ...>`, anything
  with a `style` function; nothing in a value is read as markup), or
  `span(text, "bad")`.  help texts, the problems of the parser and the introductions of a usage are `Line`s too.  a
  backtick in a plain text is just a character (nothing reads it at run time: dev/REVIEW.md, A1), so what is typed is
  always a `code` span, and a plain string with backticks in an error or a warning (messages are one colour) is drawn as it
  is.  never `stdout.say`/`echo`: a test fails
  (`tests/core/test_globals.nim`), except for output meant for programs (the completion scripts).

### tests

* `std/unittest`, mirroring the source tree (`tests/<dir>/test_<file>.nim`, all imported by `tests/all.nim`; **when source moves, its tests move with it in the same commit**; a test file may cover its neighbouring files, and a
  module that only wires others together (`package.nim`, a command that is tested through its parts) may have none);
  test names are plain sentences.  `nimble test` (optimised, with run-time checks; the two builds at once and the tests in
  parallel shards, each suite run by name: `tools/testrun.nim`, so a `suite` name is a plain literal, and a suite that ran no
  test, as one whose file `tests/all.nim` does not import, fails the run) is the one to run often;
  `nimble testdebug` for tracking down a failure.
* small cases are built by hand (`tests/support/`); behaviour that must match the FIT SDK uses real files
  (`../choochoo/data/test`, named once in `tests/support/choochoo.nim`: without it the tests stop; `nimble csvreport`
  compares our CSV with the SDK's).  a test that reads the whole source for a class of bug reads it with
  `support/sources` (from the repository, never empty), not with a walk of its own.  error paths are tested; a bug fix
  comes with a test.
* tests never use the network or the real cache: every `Globals` in a test says `offline: true`.
* one logical step per commit, tests passing in each; the message has a summary line and a short paragraph on why.
