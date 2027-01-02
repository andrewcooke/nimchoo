
# nimchoo

a reworking of choochoo (usually in the `choochoo` directory beside
this one): a collection of lightweight tools in place of a monolithic
web service, a simpler database schema (SQLite with SpatiaLite),
simpler displays, nim in place of python (with an emphasis on
functional programming), more tests, and ai for development.

## rules

* i will generally discuss a change before implementing it.  don't
  switch from discussion to implementation without my approval.
  
* this account has sudo privileges, but you MUST NOT use sudo
  yourself: ask me to run the command.

* this is a newly installed VM, so common commands may be missing: ask
  me if you want something installed.

## development process

* we will not follow a long-term plan.  we will not create plans from
  reviews.  instead, i manage a pool of ideas and you manage a pool of
  bugs.  we will choose an idea or bug to work on until it is complete
  or we find it no longer productive.  then we will switch to
  something else.  occasionally we will have critical reviews which
  may extend the pool of bugs.

* the pool of bugs should shrink: when we work in a file that has
  bugs, propose fixing one or two of them as well (a commit each).
  a P3 that neither of us would ever do is deleted, once i have seen
  which.

* bugs are in dev/BUGS.md; ideas are in dev/IDEAS.md.  ask me before
  editing these files, but for removing an entry that is finished.
  TODO.md is a short term stack for pushing pending tasks when working
  on complex problems.

## where things are

* `src/` (the program), `tests/`, `tools/` (developer tools), `dev/`
  (the notes), `README.md`, `NOTICE`, `CLAUDE.md` (and `AGENTS.md`, a
  link to it), `nimchoo.nimble`, `config.nims`,
  `.githooks/`.
  
* the built-in FIT profile is
  `src/nimchoo/pkg/format/fit/Profile.xlsx` (embedded into the
  program).

* **dev/DATABASE.md** has the rules of the schema: fragments and
  their checksums, squashing, who owns and who may touch a table.

* **dev/HISTORY.md** holds finished work and the reasons behind
  decisions: read it for *why*.  its names of commands and files are
  those of their time, so it is not current guidance.
  
## how we work

* i am exact about what is seen (output, behaviour, limits); how the
  code does it is for you to choose, with the whole program in mind.
  at a design point, offer two or three options and a recommendation
  rather than one design.

* when a feature fits badly on what exists, say so and propose
  changing what exists (within the package rules) rather than working
  round it.

* at a design point, look for the shape in which the whole is
  simplest, not the smallest change to what exists: for each option,
  say what the internals become (types, functions, special cases
  added or removed), and prefer the one that leaves fewer concepts,
  even if it means rewriting what exists.

* when you change a function, reread all of it (and what it calls)
  against these rules, not only the lines you wrote, and say what you
  find, even when it is not yours to fix now.

* a claim that something is faster, smaller or better comes with a
  measurement, or with before-and-after examples where there is no
  ground truth (then say so, and propose how to judge: examples
  together, the old choochoo, a measurement).

* one logical step per commit, tests passing in each; the message has
  a summary line and a short paragraph on why.  push after each
  commit, no need to ask; ask before a forced push.

* when you finish changing the code (especially after a long stint),
  run `~/reboot.sh` in the background: it rebuilds the executable i
  use and repopulates the database.  no need to ask first or to wait
  for it; present the results meanwhile.

### choosing resources and libraries

* take the time to find a good resource (a data source, a library, a
  format): this is a personal project, with no time pressure.

* **having to work round errors in other people's work is a
  negative.** if a data source or a library has problems (invalid
  data, wrong answers, a missing feature), do not quietly build a
  workaround: stop and tell me what is wrong, what the workaround
  would be, and what the alternatives are.

* prefer clean licences (public domain over attribution), small size,
  and resources that let the work be done in the database (sql,
  spatialite) rather than in hand-written code.

### no past to protect

there are no users, no deployments and no permanent data: the database
is rebuilt from the FIT files at will, and the cache can be deleted.
the exception is what is given by hand (a name, a landmark, an FTHR):
it is kept as the commands that give it, and given again at every
import (`db/given`).  so:

* "it keeps the results the same" is not a reason, for or against.
  decide by which option is *better*: more correct, simpler, faster,
  clearer, better looking.  results that change because something was
  improved are the point.
  
* keep nothing for compatibility: no aliases, no migration of old
  stored forms.  rebuild instead.

* what is still worth saying about a change: what will be different,
  and how to rebuild, in a line.

## the packages

nimchoo is a set of **packages**, to keep it modular, which makes it more reliable and easier to maintain.  the example
to think with is an addition from outside: a package can be added without editing the others.  the
design, and the rules in full, are in `dev/PACKAGES.md`; **what a package is for, what it owns and its rules are in the
`##` comment at the top of its `package.nim`**: read it before working on a package (`nch packages NAME`).  the program
describes itself: `nch packages` (`--points`, `--point POINT`, `--graph`), `nch db` (the tables), `nch --config`.

## the commands

how each command behaves is in its usage (`nch CMD --help`) and its package's documentation, not here.  the conventions
every command follows:

* **a type in the database has a plural command** managing the
  collection (`activities`, `climbs`, `segments`, `users`, `models`,
  `impulses`, `landmarks`, `tags`): `TYPE [which ones] [action]`; a named type takes a NAME,
  activities take criteria or the selection.  **commands about
  anything else are singular** (`map`, `calendar`,
  `fit`, `log`, `cache`, `db`, `import`).  **`nch` alone is the
  summary**: the selected activities one at a time in the window,
  exploring the selection the commands set (it never changes it), with
  the page of the subjects under it.

* **the selection** is what commands that work on activities use by
  default; **`--all` means everything**, wherever the default is the
  selection.  a selection belongs to one user.
  
* **every `--delete` asks first** (`core/ask`); `-y` answers yes and
  `--no` no; with no terminal and neither, the answer is no.  there is
  no `-f`.  even with `-y` there is a pause before deleting unless two
  `-y` are provided.
  
* **a view shows a subject** (`calendar`, and the summary,
  `nch` alone, which reaches the other subjects by jumps), or, for
  `map`, always the selected activities (the climbs and segments
  selected are filters on it), from what the packages contribute;
  views are live (made again from the data on every request).

* **no ids anywhere**: an id is internal, never typed nor shown.  only a
  web page and the program pass them to each other (`--things 12,15`); an
  option for that says "internal use only" in the help.

* **options**: a list option has a plural name, space-separated values
  and a placeholder like `--tags TAG...`; a position is `LAT,LON`;
  `--from` is where a thing starts and `--near` where its route
  passes; a range is `a..b`; every distance and duration typed carries
  its unit, and a unit the program fills in is always confirmed
  (`core/unitfix`).

* **options describe themselves**, and each command declares its modes
  as the lines of its synopsis (`core/modes`); the usage,
  completion and a page's address are made from them.  `parseArgs`
  gives a `Parsed[T]`.

## writing code

* **one fact, one place.** a list of names, options or kinds is
    written once and everything else is made from it.

* **parse, don't validate.** input becomes a type that can only hold
  valid values (variant objects, enums, distinct types, `Option`).
  **one meaning, one representation**: no "" or -1 standing for "none"
  beside an `Option`.
  
* **a constant that describes output** (a width, a count) has a test
    that checks the output against it.

* **a missing abstraction is the bug.** when fixing a bug, fix its
    class, with a test that would catch the next one.

* **a column says its unit** (`distance_m`, `elapsed_s`, an instant
    `start_epoch`, an encoding `values_f64`).

* **let the database do database work**: filtering, joining, ranking
  and spatial search are sql.  values are bound by name, never put
  into sql text (`db.scalar(int, "... where gain_m > :gain", gain =
  100.0)`); a query built from pieces is an `Sql`.  but measure:
  comparing geometry pair by pair was faster in nim.

* **time a new query, or a new loop over the rides, on (a copy of) the
  real database**, and tell me if it takes more than 0.5 s.

* **a failure is never stored as a result**: raise, or warn and leave
    the work undone.

* **delete dead code and stale docs in the same commit** that makes
  them dead.

* **`nimble unused` lists only operators** (and the procs Nim calls
  by name: `hash`, `$`) that complete a type; anything else it lists
  is deleted, or loses its `*`.  a symbol exported only for tests is
  kept only where its module's `##` comment says so (`parseOptions`).
  it takes minutes, so run it in the background before a review, not
  after each piece of work, and fix what it finds in a commit of its
  own.

### errors

* **bugs are Defects**: `doAssert`/`raiseAssert`, never caught.  a
  lookup that must succeed uses `must` (`library/lookup`).

* **input we cannot use is an exception**, a subtype of `NchError`
  (`core/errors.nim`), listed in `{.raises.}`.  corrupt input must
  never reach a Defect (the fuzz tests check FIT files, zip files and
  workbooks).

* **ordinary absence is an `Option`**.

* **a download that fails** is warned of and not retried in the
  same run; the work that does not need it goes on, what needs it is
  left undone and shown so ("not yet named"), with no other source
  tried in its place, and the next run that would fetch it naturally
  tries again.

* **oddities we can recover from are warnings**, collected
    (`library/warnings`), never printed by library code.

* `try` only at boundaries: the commands, and where a third-party call
  is wrapped into one of our errors.  never `except
  CatchableError`/`Exception`, except at the top of a thread or server
  loop and round a third-party call that may raise anything
  (`tests/core/test_excepts.nim` lists the places).
  
* every module starts with `{.push raises: [].}` after its imports
  (except `package.nim`, the generated registry, and those listed in
  `tests/core/test_rules.nim`).

* a command's `run(globals, args): int` raises nothing; 0 for success,
  1 when the work failed (one line on stderr), 2 for a usage error.

### javascript

* the scripts of a web page are plain javascript: no packages but the
  library that draws (leaflet), nothing to build.  they are part of the
  program, files beside the nim that makes the page; the html has none
  but the object `page`, which is all that the page is given.

* **all that is set on a page is in one object**, which one function
  changes; what is shown is made from it, and is kept nowhere else.  a
  drawing that is slow is done again only when what it is made of has
  changed (`onChange`).

* what can be worked out is worked out by functions that touch neither
  the page nor the state, in files of their own (`state.js`,
  `lines.js`, `places.js`), so that node can test them.

* a name or a number that nim has too is given in `page`, not written
  again.  text from the data goes in as text (`textContent`), never as
  html.

* a script opens with a comment saying what it is for, and so does each
  function whose name does not say it all.  comments are wrapped at 120
  columns, and the rules for comments and names are those of nim.
  nothing formats the scripts.

* `nimble test` runs their tests in node, with a stand-in for the
  browser (`tests/view/map/browser.js`).  `nimble pages` runs the page in
  a real firefox, scene by scene: when a page has changed, and before a
  review.  `nimble pages times` is how long it takes with every ride.

### style

* nim 2.2 or later; the standard library first; third-party: zippy,
  db_connector, checksums; SQLite with SpatiaLite.  compiler-checked
  beats convention (`raises`, `case` over enums with no `else`,
  distinct types).

* formatted with `nph` via `nimble fmt` (which also orders the
  imports): nothing formats as files are edited, so run it before
  committing.  the hook `.githooks/pre-commit` refuses unformatted
  files (once per clone: `git config core.hooksPath .githooks`).

* every module opens with a `##` comment saying what it is for, and
  `##` documents each exported thing.  comments say *why*, only where
  the code cannot: rewrite the code to be clear before adding a
  comment.  comments stand alone: no references to notes (but
  dev/PACKAGES.md and dev/DATABASE.md), reviews or dates; history belongs in dev/HISTORY.md.
  
* `camelCase` for procs, variables, fields and constants; `PascalCase`
  for types; lower-case one-word module names; enum members carry a
  short tag of their type (`wkDataSize`).  export only what other
  modules need.
  
* `func` for pure functions, `proc` for effects; results returned, not
  written to out parameters; `let` by default; no module-level mutable
  state (the exceptions are listed in `tests/core/test_rules.nim`).
  templates only where a proc cannot do it; macros only when they
  remove real repetition.
  
* no compiler warnings, in any build.

### output

* **everything a person reads is in the theme**: a command writes with
  `g.show(osOut, line)` and `failure(g, ...)`; never `echo` or
  `stdout` (a test fails), except output meant for programs.
  
* **a line a person reads is markup, `~"..."`** (the braces and
  formats of `fmt`, and styles: `~"<good imported> {n} files, see `nch
  log`"`).  what goes into `{...}` is plain text, so a list of typed
  names is `codeList`, and a line is joined from lines, never made as
  a string first.  `fmt` stays for the text of one value, for messages
  (one colour), for the log, and for text not for the terminal.
  
* how numbers, units, tables and styles are written is in the `ui`
  package's documentation (a number carries its unit in a table's
  cell as everywhere else, `63.7km`, and the heading is the value's
  name, `distance`).

## tests

* `std/unittest`, mirroring the source tree
  (`tests/<pgkind>/<package>/test_*.nim`, all imported by
  `tests/all.nim`); when source moves, its tests move with it.  test
  names are plain sentences.
  
* `nimble test` is the one to run often (optimised, with run-time
  checks, in parallel shards); `nimble testdebug` for tracking down a
  failure.

* **keeping the tests quick is a priority**, as it decides how fast we
  can iterate: a new test uses the smallest world that shows the
  thing, and one that is slow is made faster, or split so that the
  shards share it, never skipped.
  
* behaviour that must match the FIT SDK uses real files from
  `../choochoo/data/test`; without them the tests stop.  a test that
  reads the source for a class of bug uses `support/sources`.
  
* error paths are tested; a bug fix comes with a test.  tests never
  use the network or the real cache (`offline: true`).
