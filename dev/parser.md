# The command line parser: modes declared, not checked by hand (the design, 2026-11-30)

Done: step 1 (`core/modes`, `parseModes`, completion by mode, the synopsis from the modes), step 2 (plot and map,
the pages' addresses from the worker's mode), step 3 (climbs; `near.placePiece`) and step 4 (activities, tags, ff:
the editable package gives the modes of `--add`/`--edit` and the piece `VALUES`, made from the attributes; tags' rename mode is `--names PATTERN... [--within] --rename NEW`, as it needs one tag named; the synopsis ends with "where:" lines, what each piece named stands for; the options are listed under the pieces, `level` gone).  Step 5 begun: calendar (with it `PositionalDoc.most` and `tooManySubjects` went).  `--within` alone is refused in activities and climbs (the author, 2026-11-30: it would only show the selection).  Agreed by the author (2026-11-30), with the decisions at the end; revised the same day after a critical review (a fresh
reader: the flat lines did not fit activities, the overlap test and the messages were wrong; section "The review").
TODO.md, "Foundations" 1; option B chosen: each command declares its modes, and the parser refuses what no mode
lists.

## Why

Today (`util/args/args.nim`) a command's `Spec[Raw]` lists its options; the parser walks the words and each option's
`apply` fills a field of the command's `Raw`, whatever else was given.  Then the command's `finish(raw)` checks the
combinations it thinks of and builds the params (a variant on the action).  What it does not think of is silently
accepted:

* `nch plot ff --stop` stops the server and ignores `ff`;
* `--after A --after B` keeps B (every single-value option, every command);
* the checks are long and written by hand: `climbs/params.nim` `finish` is about 80 lines over `--edit`, `--rename`,
  `--auto`, `--retire`, `--unretire`, `--retired`, `--duplicates`, `--delete`, `-v`, `--everyone`, the criteria and the
  steps (`subject/steps.stepProblem`); activities' `finish` 60 more; `web/webopts.webMode` and plot's `finish` another 50;
* the synopsis is a second list, written by hand, and has drifted: plot's leaves out `--worker`, `--frame` and
  `--activity`; activities' leaves out `--rename`; climbs' puts `[--db PATH] [--user NAME]` on three lines of ten;
* a page's address is checked against a third list (`Opt.address`, the server's allow-list), so `/plot?activity=5` is let
  through and fails in the worker.

The modes are already there, in the synopses and in the params' variants, and the synopses already use a grammar with
nesting (activities: `[CRITERIA [--within] | --all] --delete`).  The design makes those lines the declaration.

## The design

### 1. A mode is a line of the synopsis

Each command has an enum of its modes, and for each a line written as the synopsis shows it, minus `nch COMMAND`, with a
one-line summary:

```nim
type ClimbMode = enum
  cmSelection, cmFound, cmAll, cmDelete, cmEdit, cmRetired, cmDuplicates

const climbModes: array[ClimbMode, Mode] = [
  cmSelection: mode("[-v] [--everyone]", "the climbs selection"),
  cmFound: mode("CRITERIA [--invert] [--within | --also] [--select] [-v] [--everyone]", "the climbs the criteria find"),
  ...
]
```

An `array` indexed by the enum: the compiler refuses a mode with no line.  A mode may be `hidden` (for programs: the
page's worker), left out of the synopsis and the completion.

### 2. The grammar, with nesting

```
line  := item*                  the options in any order on the command line
item  := --opt [META]           an option, with its value's placeholder if it takes one
       | NAME | NAME...         the positional (one, or any number); only at the top of a line
       | PIECE                  a piece the spec names (below)
       | [ alt ]                optional: none of it, or one alternative
       | ( alt )                required: exactly one alternative
alt   := line ( " | " line )*   alternatives; `|` with spaces round it (`LAT,LON|PLACE|latest` is one placeholder)
```

* **Nesting means "goes with"**: in `[--frame FRAME [--activity N]]` `--activity` is only allowed with `--frame`; in
  `[PLACE [--radius DISTANCE]]` `--radius` only with `--from` or `--near`.  So no `needs` on an option: the line says it.
* **A required part is never empty**: `(...)` and a bare `PIECE` need at least one option of theirs given.
  `--edit NAME ([--fthr BPM | --clear-fthr] [--rename NEW] [--default])` (users) is an edit that changes something;
  `[PIECE]` may be empty (ff: `--add NAME [--base NAME] [VALUES]`).
* **A piece** is a named line (`pieces:` of the spec), written once and used in several modes, and carrying its own
  exclusions (`[--dates DATE... | [--after TIME] [--before TIME]]` inside the filters).  It has words for the messages
  ("a filter (`--names`, `--tags`, `--distance` ...)").  A piece may be built when the program runs: the criteria that other
  packages contribute (`--climbs`) are added to activities' filters from the registry.
* **The names are checked**: every `--opt` is a name of an option of the spec, every META is that option's `metavar`, the
  positional's NAME is the spec's (`PositionalDoc` gets a `name`, and its count comes from the lines: `most` goes), every
  PIECE is defined.  A test over every command (the contributed criteria included, so with the registry).
* **The meaning** is the expansion of each line into flat forms (each `|` makes one form an alternative; nesting adds the
  outer part's requirement to the inner one's options).  A flat form is: the options allowed, the sets of which at least
  one is needed, the sets of which at most one may be given, and the number of positionals (a range).  The implementation
  may keep a plain `[--a | --b]` as an at-most-one set without expanding it; the meaning is the same.  Expansion is the
  meaning because an option may be in two alternatives (activities' `-n` with `--all` and inside the criteria): constraints
  on single options cannot say that.
* `-h` and `-y`/`--no` are in every mode, unwritten.  A single-value option or a flag is given at most once ("`--after` is
  given twice"); a list option given twice is one list.

### 3. Values are not modes: `latest`, `previous`

A mode says which options go together; what a value means is read, as now, by the option's `apply` into a typed value
(`--from latest`: `Spot(kind: nkLatest)`; `--distance latest~10%`, `--names previous`: a reference).  So:

* the order of the search (the filters, `latest`, the filters that use it) stays the command's (`activities/command.nim`);
* "latest and previous cannot be used together" inside one option is a relation between values: it stays in the `apply`,
  as `--after` before `--before` stays in `finish`;
* "`previous` needs exactly one selected activity" depends on the data: it stays a check when the command runs;
* `--radius` alone is `--from latest` for activities (`[PLACE] [--radius DISTANCE]` there, `[PLACE [--radius DISTANCE]]` in
  climbs), and `finish` fills in the default, as `near.settle` does now.

### 4. One search: fits, completion, overlap

Every flat form is a few kinds of constraint: options required, at least one of a set, at most one of a set, a range of
positionals.  One function, `satisfiable(form, given)`, says whether some command line that has everything in `given` (and
perhaps more) fits the form: start from `given` and what the form requires; for a set of which at least one is needed and
none is there, try each of its options in turn (refusing a choice that breaks an at-most-one set or is not allowed).  The
sets are few (under ten in a form), so the search is small.  It is used for:

* **fits**: what was typed fits a form when it is allowed there and nothing has to be added;
* **completion**: offer an option when what is typed, with it, is still satisfiable in some shown mode (after
  `nch climbs --edit X`, the four changes; after `nch plot --stop`, no subject and no `--frames`); not an option already
  given (unless a list), not the options of hidden modes only.  Values are completed as now, by the option's `completion`;
* **no two modes overlap**: a test, for every pair of modes of every command, that no form of one and form of the other
  are satisfiable together (the forms' constraints joined); so the order of the lines never decides;
* **nothing dead**: a test that every option of every form can be given in some line that fits it, and every option of the
  spec is in some mode.

### 5. The order of the checks

1. the walk, as now: an unknown option, a missing value, a value its `apply` refuses (so `nch plot --stop --after nonsense`
   says what a day is, not that `--after` does not go with `--stop`), an option given twice;
2. `-h`: help, whatever else was given (as now, after the walk);
3. the mode: the form that fits, or the message (section 6);
4. `finish(mode, raw)`: the params, with what is left of relations between values;
5. a number given without its unit: the question (`pkUnit`), only now, when the line fits a mode (as today: after
   `finish`), so a line that fits no mode gets the mode's message and no question; `unitRetry` parses the corrected line
   again, through every step.

### 6. The messages, made from the modes

A mode's **key** is the options every one of its forms requires (`cmEdit`: `--edit`; `cmDelete`: `--all` and `--delete`;
`cmFound` and `cmSelection`: none).  The modes **asked for** are those with a key, all of it given; when one's key holds
another's, only the larger counts (`--all --delete` asks for `cmDelete`, not also `cmAll`).  If none is asked for, the
modes with no key are.  Then, the first that applies:

1. two modes asked for: "`--edit` and `--delete` cannot be used together" (their keys);
2. the positionals: "`--stop` takes no subject", "takes at most one subject" (the positional's NAME, in lower case);
3. in the modes asked for, the form closest to what was typed (the fewest options to take away or add; the first in the line on
   a tie), and its first problem:
   * an option it does not allow: with a key, "`--select` does not go with `--delete`"; without one, where the option
     does go: "`--rename` goes with `--edit NAME`", "`--select` goes with criteria or `--all`" (the keys of the shown modes
     that allow it, a piece by its words; if only hidden modes allow it, rule 4);
   * an option whose form lacks a part it goes with (its outer part, or a required part beside it): "`--activity` goes
     with `--frame FRAME`", "`--invert` goes with a filter (`--names`, `--tags`, `--distance` ...)";
   * an at-most-one set broken: "`--within` and `--also` cannot be used together";
   * a required part missing: "`--edit` needs one of `--rename NEW`, `--auto`, `--retire`, `--unretire`";
4. an option that only a hidden mode takes: "`--frame` is for programs (with `--worker`)".

The wording is generated, so it is the same in every command; hand-written hints are dropped (the help says them).  The
table below is a test: each command line gives exactly that message.

| typed                                   | message                                                                  |
|-----------------------------------------|--------------------------------------------------------------------------|
| `nch plot ff --stop`                    | `--stop` takes no subject                                                |
| `nch plot --frames heat`                | `--frames` goes with `--file`                                            |
| `nch plot --file --start`               | `--start` does not go with `--file`                                      |
| `nch plot --frames x --stop`            | `--frames` does not go with `--stop`                                     |
| `nch plot --frame x`                    | `--frame` is for programs (with `--worker`)                              |
| `nch climbs --rename X`                 | `--rename` goes with `--edit NAME`                                       |
| `nch climbs --edit X`                   | `--edit` needs one of `--rename NEW`, `--auto`, `--retire`, `--unretire` |
| `nch climbs --edit X --auto --retire`   | `--auto` and `--retire` cannot be used together                          |
| `nch climbs --edit X --rename Y --radius 3km` | `--radius` does not go with `--edit`                               |
| `nch climbs --names x --within --also`  | `--within` and `--also` cannot be used together                          |
| `nch climbs --select`                   | `--select` goes with criteria or `--all`                                 |
| `nch climbs --retired -v`               | `-v` does not go with `--retired`                                        |
| `nch climbs --edit X --retire --delete` | `--delete` does not go with `--edit`                                     |
| `nch activities -n 5 --invert`          | `--invert` goes with a filter (`--names`, `--tags`, `--distance` ...)    |
| `nch activities --names x --delete --select` | `--select` does not go with `--delete`                              |
| `nch activities --dates D --after T`    | `--dates` and `--after` cannot be used together                          |

### 7. Where the code goes

`core/complete.nim` reads a command's `ArgsDoc` (`core/optdoc.nim`), and `core/` cannot import the `util/args` package.  So
the grammar, the expansion, `satisfiable` and the messages live in `core/` (`core/modes.nim`, beside `optdoc.nim`), and
`ArgsDoc` carries the modes, the pieces and the positional's name; `util/args` uses them to parse, `core/complete` to
complete, and the server to check an address.  One search says what fits and what can still fit.

### 8. What is made from the modes

* **the synopsis**: `usage:` and a line a shown mode, `nch COMMAND` and the line as written, its summary beside it, laid
  out as the options are (`usage.optionLines`: a column, and a line too long for it has its summary under it); the lines
  wrapped to the room between items.  The options before the command are shown once, on the first line, as the command
  reads them: the command passes which to `usage.modeSynopsis` (`dbAndUser`, `dbOnly` or "": `fit` takes neither, `db` only
  `--db`), where its hand-written synopsis said it before (built so, not with a field of `CommandDecl`: the usage is made in
  the command, which does not see its declaration).
* **the completion** (section 4).
* **a page's address**: the options a page may be given are those of the worker mode (hidden), less `--worker`: a flag
  for a flag, a value for one value (its `valid` kept); a list option is never there (a test: no worker mode has one).
  `Address` and `Opt.address` go.  The server runs the matcher on the address before starting a worker, so a bad address
  is refused at once.
* the options' help stays on each `Opt` (the option list as now); the introduction and the notes (the numbered steps of a
  search) stay prose, by hand.

A list option takes the words up to the next option (as now): `nch plot --file --frames a ff` reads `ff` as a frame, and
the line fits with no subject.  The usage says so where a command has both (the subject is typed first by convention).

## The commands worked out

### plot and map: the web modes, shared

`web/webopts.nim` gives the modes of a view, `WebKind` being the enum, the view's own parts passed in:

```nim
func webModes*(view, file, worker: string): array[WebKind, Mode] =
  [
    wkServe: mode(fmt"{view} [--start] [--port N] [--new-token]", "show the page in the browser"),
    wkFile: mode(fmt"{view} --file {file}", "make the files and print where"),
    wkWorker: mode(fmt"{view} --worker {worker}", hidden = true),
    wkStop: mode("--stop [--port N]", "stop the server"),
  ]

# plot
webModes(
  "[SUBJECT] [--after DAY] [--before DAY]",
  file = "[--frames FRAME...]",
  worker = "[--frame FRAME [--activity N]]",
)
```

```
usage: nch [--db PATH] [--user NAME] plot [SUBJECT] [--after DAY] [--before DAY] [--start] [--port N] [--new-token]
                                                                                       show the page in the browser
       nch plot [SUBJECT] [--after DAY] [--before DAY] --file [--frames FRAME...]      make the files and print where
       nch plot --stop [--port N]                                                      stop the server
```

`webMode` (25 lines of checks) goes; `WebArgs` stays as the fields the options fill, and `webParams(kind, args): WebMode`
builds the variant.  Plot's `finish` keeps `--after` before `--before` and nothing else; `--activity`'s number is read in
its `apply` (a text read in `finish` today: parse, don't validate).  Every line a page's address can make (the view's part)
fits the worker mode, as the view's part is the same.  Calendar does not use `webopts` (its synopsis shows no web
options): see how its are made (`web/view.nim`) when it is converted.

### climbs

```nim
pieces: [
  piece("PLACE", "[--from LAT,LON|PLACE] [--near LAT,LON|PLACE]", "`--from` or `--near`"),
  piece("CRITERIA", "[--names TEXT...] [--ridden] [PLACE [--radius DISTANCE]] [--categories CAT...]", "criteria"),
]
modes: [
  cmSelection:  mode("[-v] [--everyone]", "the climbs selection"),
  cmFound:      mode("CRITERIA [--invert] [--within | --also] [--select] [-v] [--everyone]", "the climbs the criteria find"),
  cmAll:        mode("--all [--select] [-v] [--everyone]", "every climb"),
  cmDelete:     mode("--all --delete", "delete every climb and start again"),
  cmEdit:       mode("--edit NAME (--rename NEW | --auto | --retire | --unretire)", "change one climb"),
  cmRetired:    mode("--retired", "the retired climbs"),
  cmDuplicates: mode("--duplicates", "the climbs that largely overlap"),
]
```

`finish(mode, raw)` becomes a `case` over the mode building the params (about 30 lines, from 80); `stepProblem` goes:
every rule in it is in the lines.  `cmFound` and `cmAll` both give `caList` with `lkFound`, as now.  Changed for the person
typing: `nch climbs --all --names x` is refused (decided); the repeats; the generated wording.

### activities

```nim
pieces: [
  piece("PLACE", "[--from LAT,LON|PLACE|latest] [--near LAT,LON|PLACE|latest]", "`--from` or `--near`"),
  piece("FILTERS",
    "[--names TEXT...] [--starts TEXT...] [--paths TEXT...] [--tags TAG...] [--distance RANGE] [--active RANGE] " &
    "[--dates DATE... | [--after TIME] [--before TIME]] [--gps | --no-gps] [PLACE] [--radius DISTANCE]",
    "a filter (`--names`, `--tags`, `--distance` ...)"),          # and the contributed criteria (`--climbs`), added at run time
  piece("LIMIT", "-n N | --oldest N", "`-n` or `--oldest`"),
  piece("CRITERIA", "FILTERS [--invert] [LIMIT] | LIMIT", "criteria"),
]
modes: [
  amSelection: mode("[-v]", "the selection"),
  amFound:     mode("CRITERIA [--within | --also] [--select] [-v]", "the activities the criteria find"),
  amAll:       mode("--all [LIMIT] [--select] [-v]", "every activity"),
  amDelete:    mode("[CRITERIA [--within] | --all [LIMIT]] --delete", "delete them (with neither, the selection)"),
  amRename:    mode("[CRITERIA [--within] | --all [LIMIT]] --rename", "name them again (with neither, the selection)"),
]
```

Five lines (today three, `--rename` missing).  Every check of activities' `finish` is in them except `--after` before
`--before`: `--all` with filters (not in `amAll`), `--delete` and `--rename` with `--select`, `-v` or `--also` (not in their
lines), `--invert` without a filter (only after `FILTERS`), `--newest` with `--oldest` (`LIMIT`), `--dates` with
`--after`/`--before` (in `FILTERS`), and `stepProblem`.  `--gps`/`--no-gps` move from their `apply` into `FILTERS`.  A limit
alone is criteria (`-n 5`: the five newest), as now.  `finish` builds the scope from what was given (`scopeOf(raw)`, shared
by the list, delete and rename) and the action from the mode.

### the others, in brief

* **tags**: a piece `SCOPE` = `--all | --names PATTERN... [--within]`; modes list `[SCOPE]`, add `[SCOPE] --add TAG...`,
  delete `[SCOPE] --delete`, rename `[SCOPE] --rename NEW`.  `--within` is in each command's lines where it goes (tags and ff
  under `--names`, climbs and activities beside the criteria): `stepOptions` gives the options, not where they go.
* **ff**: as its synopsis today, with `[VALUES]` a piece built at run time from the models' parameters.
* **users**: `--edit NAME ([--fthr BPM | --clear-fthr] [--rename NEW] [--default])` (an edit that changes nothing is refused).
* **log**: `[COMMAND...] [EVENT...]` is one positional whose words the command sorts: written `[NAME...]` (one positional a
  command), the help says what a name may be.
* **the options before the command** (`parseLeading`): not modes; `--db`, `--user` and the command's name, as now.
* cache, import, fit, db, landmarks: fit as they are.

## The steps

1. `core/modes.nim`: the grammar, the expansion, `satisfiable`, the messages, with tests of their own; `ArgsDoc` carries
   the modes; `util/args`: at most once, `Spec` gets `modes` and `pieces`, `parseCommand` gives `finish(mode, raw)`;
   `core/complete` completes by mode; the synopsis made from the modes; `CommandDecl` says which options before the command
   it reads.  A spec with no modes keeps today's behaviour, for the time of the migration only.  Tests: the names, no
   overlap, nothing dead, the table of messages (for the commands converted).
2. plot and map (`webModes`), and the server's allow-list from the worker mode (`Address` goes).
3. climbs.
4. activities (with the contributed criteria), then tags and ff (the shared step options).
5. the others, one commit each, calendar among them; then a spec must have modes (the empty case deleted).

## The review (2026-11-30)

A fresh reader found, in the first version: the flat lines needed about fifteen for activities and could not say
exclusions inside a group, an option that needs a group, or an optional group (so nesting, pieces and non-empty required
parts); the overlap test was neither sound nor complete (so `satisfiable`, also used for completion and the test of dead
options); the message rules failed for a mode with nothing required, for one mode inside another, and for positionals
(so keys, the larger key, an order, a rule for positionals and hidden modes); `needs` was checked before the mode, giving
advice that the next error contradicts (so nesting, inside the mode); the address allow-list and the worker mode kept one
fact twice (so one); `ArgsDoc` lacked what the matcher needs; the options before the command are in no spec; calendar does
not use `webopts`.

## Decided (the author, 2026-11-30: all as recommended)

1. **The lines are the declaration**, read by a small grammar (with nesting, after the review); not modes as data.
2. **A list option given twice is one list**; a single-value option or a flag given twice is refused.
3. **`--all` with criteria is refused in climbs**, as `nch activities` already refuses it.
4. **A command line that fits no mode gets one sentence**, as in the table.
5. **`--worker` is hidden** from the synopsis and the completion; its options stay in the list.
6. **Each mode has a one-line summary**, shown beside its line in the synopsis.
