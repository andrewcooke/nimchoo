# nimchoo

a reworking of choochoo (usually in the `choochoo` directory beside this one): a collection of lightweight tools in
place of a monolithic web service, a simpler database schema (SQLite with SpatiaLite), simpler displays, nim in place of
python (with an emphasis on functional programming), more tests, and ai for development.

## rules

* i will generally discuss a change before implementing it.  don't switch from discussion to implementation without my
  approval.
* this account has sudo privileges, but you MUST NOT use sudo yourself: ask me to run the command.
* this is a newly installed VM, so common commands may be missing: ask me if you want something installed.

## where things are

* `src/` (the program), `tests/`, `tools/` (developer tools), `dev/` (the notes), `README.md`, `TODO.md`, `NOTICE`,
  `CLAUDE.md` (and `AGENTS.md`, a link to it), `nimchoo.nimble`, `config.nims`, `.github/`, `.claude/`, `.githooks/`.
* git-ignored output: `nch` (the program, `nimble prod`), `build/` (`build/nch-test`, the test build), `.fuzz/`, `doc/`
  (`nimble docs`, also published by github pages).
* the built-in FIT profile is `src/nimchoo/pkg/format/fit/Profile.xlsx` (embedded into the program).
* **TODO.md** holds open work only: when something is done, delete it from TODO.md in the same commit.
* **dev/HISTORY.md** holds finished work and the reasons behind decisions: read it for *why*.  its names of commands and
  files are those of their time, so it is not current guidance.
* **dev/review-7.md** is the latest review of the code (2026-12-09).  the other files in `dev/` are design notes, one per
  feature (`dev/PACKAGES.md` the package structure; `dev/NAMING.md`: naming rides after their climbs was tried and
  reverted, read it before trying again).

## how we work

* i am exact about what is seen (output, behaviour, limits); how the code does it is for you to choose, with the whole
  program in mind.  at a design point, offer two or three options and a recommendation rather than one design.
* when a feature fits badly on what exists, say so and propose changing what exists (within the package rules) rather
  than working round it.
* when you change a function, reread all of it (and what it calls) against these rules, not only the lines you wrote,
  and say what you find, even when it is not yours to fix now.
* **a step is done when** its tests pass (with a test for the class of bug, where there is one); what refers to it is
  updated (help text, package docs, CLAUDE.md, TODO.md: grep the names you changed); and the code it made dead is deleted.
* a claim that something is faster, smaller or better comes with a measurement, or with before-and-after examples where
  there is no ground truth (then say so, and propose how to judge: examples together, the old choochoo, a measurement).
* one logical step per commit, tests passing in each; the message has a summary line and a short paragraph on why.
* suggest a whole-system review at milestones (every several features), in a fresh session: each step can be right while
  the whole drifts.

### choosing resources and libraries

* take the time to find a good resource (a data source, a library, a format): this is a personal project, with no time
  pressure.
* **having to work round errors in other people's work is a negative.**  if a data source or a library has problems
  (invalid data, wrong answers, a missing feature), do not quietly build a workaround: stop and tell me what is wrong,
  what the workaround would be, and what the alternatives are.
* prefer clean licences (public domain over attribution), small size, and resources that let the work be done in the
  database (sql, spatialite) rather than in hand-written code.

### no past to protect

there are no users, no deployments and no permanent data: the database is rebuilt from the FIT files at will, and the
cache can be deleted.  so:

* "it keeps the results the same" is not a reason, for or against.  decide by which option is *better*: more correct,
  simpler, faster, clearer, better looking.  results that change because something was improved are the point.
* keep nothing for compatibility: no aliases, no migration of old stored forms.  rebuild instead.
* what is still worth saying about a change: what will be different, and how to rebuild, in a line.

## the packages

nimchoo is a set of **packages**, so that it can be extended by adding a package without editing the others.  the
design, and the rules in full, are in `dev/PACKAGES.md`; **what a package is for, what it owns and its rules are in the
`##` comment at the top of its `package.nim`**: read it before working on a package (`nch packages NAME`).  the program
describes itself: `nch packages` (`--points`, `--point POINT`, `--graph`), `nch db` (the tables), `nch --config`.

* a package is a directory `src/nimchoo/pkg/<pgkind>/<name>/` with a `package.nim`: its `##` documentation (the first
  line a summary of up to 100 characters), then one constant, `package`: `depends`, `fragments`, `commands`, `defines`
  (its extension points) and `contributes`.  the pgkinds (library, resource, format, spine, reference, registry,
  activity, view) and what each may depend on are in `core/kinds.nim`.
* `core/` is not a package: the types every package shares (errors, ids, `Package`, `Globals`), the registry's order,
  ownership and access, extension points, the log, and the styled line and markup.
* **the registry**: `nimble registry` (run first by the other tasks) writes `src/nimchoo/registry.nim`, checked in; a
  test fails if it is stale.  a cycle, a missing dependency, a name used twice, or a contribution to a point nobody
  defines stops the build.
* **imports**: a file imports only its own package, `core`, standard and third-party libraries, and the packages in its
  `depends` (which must also name the packages whose tables it reads in SQL); the pgkind limits the rest.  checked by
  `tests/core/test_imports.nim`.  only a `package.nim` imports a package's `command.nim`.
* **tables** belong to the package whose fragments make them; a package writes only its own and reads those of its
  `depends`, enforced by SQLite's authorizer.  **never edit a fragment that any database has had**: add a numbered file
  (the `db` package's documentation has the rest).
* **commands are in their packages** (`command.nim`, declared in `commands:`).  **no command hides a cycle**: when a
  command would need a package above its own, that package defines an extension point and the higher one contributes.
* per-second data are stored per activity, as arrays, never changed once written; other data refer to them by time,
  never by index.
* **adding a package**: the directory, its `package.nim`, the files and tests; `nimble registry`; its fragments in
  `fragments:`; a command in `commands:` with a `commandName` constant.

## the commands

how each command behaves is in its usage (`nch CMD --help`) and its package's documentation, not here.  the conventions
every command follows:

* **a type in the database has a plural command** managing the collection (`activities`, `climbs`, `users`, `ff`,
  `landmarks`, `tags`): `TYPE [which ones] [action]`; a named type takes a NAME, activities take criteria or the
  selection.  **commands about things outside the database are singular** (`map`, `plot`, `calendar`, `summary`, `fit`,
  `log`, `cache`, `db`, `import`).
* **the selection** is what commands that work on activities use by default; **`--all` means everything**, wherever the
  default is the selection.  a selection belongs to one user.
* **every `--delete` asks first** (`core/ask`); `-y` answers yes and `--no` no; with no terminal and neither, the answer
  is no.  there is no `-f`.
* **a view shows a subject** (`map`, `plot`, `calendar`, `summary [SUBJECT]`) from what the packages contribute; views
  are live (made again from the data on every request).
* **no ids anywhere**: an id is internal, never typed nor shown.
* **options**: a list option has a plural name, space-separated values and a placeholder like `--tags TAG...`; a position
  is `LAT,LON`; `--from` is where a thing starts and `--near` where its route passes; a range is `a..b`; every distance
  and duration typed carries its unit, and a unit the program fills in is always confirmed (`core/unitfix`).
* **options describe themselves**, and each command declares its modes as the lines of its synopsis (`dev/parser.md`);
  the usage, completion and a page's address are made from them.  `parseArgs` gives a `Parsed[T]`.

## writing code

* **one fact, one place.**  a list of names, options or kinds is written once and everything else is made from it.
* **parse, don't validate.**  input becomes a type that can only hold valid values (variant objects, enums, distinct
  types, `Option`).  **one meaning, one representation**: no "" or -1 standing for "none" beside an `Option`.
* **a constant that describes output** (a width, a count) has a test that checks the output against it.
* **a missing abstraction is the bug.**  when fixing a bug, fix its class, with a test that would catch the next one.
* **a column says its unit** (`distance_m`, `elapsed_s`, an instant `start_epoch`, an encoding `values_f64`).
* **let the database do database work**: filtering, joining, ranking and spatial search are sql.  values are bound by
  name, never put into sql text (`db.scalar(int, "... where gain_m > :gain", gain = 100.0)`); a query built from pieces
  is an `Sql`.
* **a failure is never stored as a result**: raise, or warn and leave the work undone.
* **delete dead code and stale docs in the same commit** that makes them dead (`nimble unused` lists exported symbols
  nothing uses).

### errors

1. **bugs are Defects**: `doAssert`/`raiseAssert`, never caught.  a lookup that must succeed uses `must`
   (`library/lookup`).
2. **input we cannot use is an exception**, a subtype of `NchError` (`core/errors.nim`), listed in `{.raises.}`.  corrupt
   input must never reach a Defect (the fuzz tests check FIT files, zip files and workbooks).
3. **ordinary absence is an `Option`**.
4. **oddities we can recover from are warnings**, collected (`library/warnings`), never printed by library code.

* `try` only at boundaries: the commands, and where a third-party call is wrapped into one of our errors.  never
  `except CatchableError`/`Exception`, except at the top of a thread or server loop and round a third-party call that may
  raise anything (`tests/core/test_excepts.nim` lists the places).
* every module starts with `{.push raises: [].}` after its imports (except the two async modules).
* a command's `run(globals, args): int` raises nothing; 0 for success, 1 when the work failed (one line on stderr), 2 for
  a usage error.

### style

* nim 2.2 or later; the standard library first; third-party: zippy, db_connector, checksums; SQLite with SpatiaLite.
  compiler-checked beats convention (`raises`, `case` over enums with no `else`, distinct types).
* formatted with `nph` via `nimble fmt` (which also orders the imports): nothing formats as files are edited, so run it
  before committing.  the hook `.githooks/pre-commit` refuses unformatted files (once per clone: `git config
  core.hooksPath .githooks`).
* every module opens with a `##` comment saying what it is for, and `##` documents each exported thing.  comments say
  *why*, only where the code cannot: rewrite the code to be clear before adding a comment.  history belongs in
  dev/HISTORY.md.
* `camelCase` for procs, variables, fields and constants; `PascalCase` for types; lower-case one-word module names; enum
  members carry a short tag of their type (`wkDataSize`).  export only what other modules need.
* `func` for pure functions, `proc` for effects; results returned, not written to out parameters; `let` by default; no
  module-level mutable state (the exceptions are listed in `tests/core/test_rules.nim`).  templates only where a proc
  cannot do it; macros only when they remove real repetition.
* no compiler warnings, in any build.

### output

* **everything a person reads is in the theme**: a command writes with `g.show(osOut, line)` and `failure(g, ...)`; never
  `echo` or `stdout` (a test fails), except output meant for programs.
* **a line a person reads is markup, `~"..."`** (the braces and formats of `fmt`, and styles: `~"<good imported> {n}
  files, see `nch log`"`).  what goes into `{...}` is plain text, so a list of typed names is `codeList`, and a line is
  joined from lines, never made as a string first.  `fmt` stays for the text of one value, for messages (one colour), for
  the log, and for text not for the terminal.
* how numbers, units, tables and styles are written is in the `ui` package's documentation (a table column of numbers
  carries its unit in its heading, `distance/km`, and its cells are bare numbers).

## tests

* `std/unittest`, mirroring the source tree (`tests/<pgkind>/<package>/test_*.nim`, all imported by `tests/all.nim`);
  when source moves, its tests move with it.  test names are plain sentences.
* `nimble test` is the one to run often (optimised, with run-time checks, in parallel shards); `nimble testdebug` for
  tracking down a failure.
* behaviour that must match the FIT SDK uses real files from `../choochoo/data/test`; without them the tests stop.
  a test that reads the source for a class of bug uses `support/sources`.
* error paths are tested; a bug fix comes with a test.  tests never use the network or the real cache (`offline: true`).
