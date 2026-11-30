# The command line parser: modes declared, not checked by hand (the design, 2026-11-30)

Agreed by the author (2026-11-30), with the decisions at the end; not started.  TODO.md, "Foundations" 1; option B chosen
(2026-11-30): each command declares its modes, and the parser refuses what no mode lists.

## Why

Today (`util/args/args.nim`) a command's `Spec[Raw]` lists its options; the parser walks the words and each option's
`apply` fills a field of the command's `Raw`, whatever else was given.  Then the command's `finish(raw)` checks the
combinations it thinks of and builds the params (a variant on the action).  What it does not think of is silently
accepted:

* `nch plot ff --stop` stops the server and ignores `ff`;
* `--after A --after B` keeps B (every single-value option, every command);
* the checks are long and written by hand: `climbs/params.nim` `finish` is about 80 lines over `--edit`, `--rename`,
  `--auto`, `--retire`, `--unretire`, `--retired`, `--duplicates`, `--delete`, `-v`, `--everyone`, the criteria and the
  steps (`subject/steps.stepProblem`); `web/webopts.webMode` and plot's `finish` another 50;
* the synopsis is a second list, written by hand, and has drifted: plot's says
  `[--file [--frames FRAME...] | --stop | [--start] [--port N] [--new-token]]` and leaves out `--worker`, `--frame` and
  `--activity` (meant, perhaps, but nothing says so); climbs' puts `[--db PATH] [--user NAME]` on three lines of ten.

The modes are already there, in the synopses and in the params' variants: climbs' synopsis has ten lines, one for each
thing the command does.  The design makes those lines the declaration.

## The design

### 1. A mode is a line of the synopsis

Each command has an enum of its modes, and for each a line written as the synopsis shows it, minus `nch COMMAND`:

```nim
type ClimbMode = enum
  cmSelection, cmFound, cmAll, cmDelete, cmEdit, cmRetired, cmDuplicates

const climbModes: array[ClimbMode, Mode] = [
  cmSelection: mode"[-v] [--everyone]",
  cmFound: mode"CRITERIA [--radius DISTANCE] [--invert] [--within | --also] [--select] [-v] [--everyone]",
  cmAll: mode"--all [--select] [-v] [--everyone]",
  cmDelete: mode"--all --delete",
  cmEdit: mode"--edit NAME (--rename NEW | --auto | --retire | --unretire)",
  cmRetired: mode"--retired",
  cmDuplicates: mode"--duplicates",
]
```

An `array` indexed by the enum: the compiler refuses a mode with no line.  The grammar is small, and flat (no nesting):

| written            | means                                                                                  |
|--------------------|----------------------------------------------------------------------------------------|
| `--x` / `--x META` | required                                                                               |
| `[--x]`            | allowed                                                                                |
| `[--a \| --b]`     | allowed, at most one of them                                                           |
| `(--a \| --b)`     | exactly one of them                                                                    |
| `CRITERIA`         | a group the spec names (`groups:`): at least one of its options, any of the others     |
| `SUBJECT`, `[SUBJECT]`, `FILE...` | the positionals: one, at most one, any number (none written: none taken) |

The `META` written must be the option's own `metavar`, and every name must be an option of the spec: a test reads every
command's lines and fails otherwise (they are read by a pure function, as the markup is; at compile time if the spec can be
made `const`, which it cannot today because it holds procs: so a test, like the registry's).

Two facts are about an option, not a mode, so they go on the `Opt`, and hold in every mode that has it:

* `needs: ["--from", "--near"]`: it goes with one of these (climbs' `--radius`; plot's `--activity` needs `--frame`).
* single-value options and flags are given **at most once** ("`--after` is given twice"); a list option given twice is one
  list (`--names a --names b` is `--names a b`).

### Values are not modes: `latest`, `previous`

A mode says which options go together; what a value means is read, as now, by the option's `apply` into a typed value
(`--from latest`: `Spot(kind: nkLatest)`; `--distance latest~10%`, `--names previous`: a reference).  So:

* the order of the search (the filters, `latest`, the filters that use it) stays the command's (`activities/command.nim`);
* "latest and previous cannot be used together" inside one option is a relation between values: it stays in the `apply`;
* "`previous` needs exactly one selected activity" depends on the data: it stays a check when the command runs;
* `--radius` alone is `--from latest` for activities: there `--radius` has no `needs` (in climbs it needs `--from` or
  `--near`), and `finish` fills in the default, as `near.settle` does now.

`-h` and `-y`/`--no` are in every mode, unwritten, as now.  `-h` wins over a command line that fits no mode, as it wins
over a finish today.

### 2. The parser finds the mode

The walk is as now (values applied to `Raw`, units noticed), and also notes which options were given and how many
positionals.  Then:

1. an option given twice: refused;
2. an option whose `needs` are not given: "`--radius` goes with `--from` or `--near`";
3. the mode that the command line fits (its required options given, nothing it does not allow, the groups satisfied, the
   right number of positionals).  There is at most one: a test checks every pair of modes of every command (one of the
   two requires something the other does not allow, or they take different numbers of positionals), so the order of the
   lines never decides;
4. none fits: the message is made from the modes (below).

`parseCommand` then calls `finish(mode, raw)`: the command builds its variant from a mode it knows to be valid.  What is
left in `finish` is relations between **values** (`--after` before `--before`), which no grammar of names can say.

### 3. The messages, made from the modes

The modes whose requirements are met are the ones asked for.  For the command line that fits none:

| typed                                    | message                                                             |
|------------------------------------------|---------------------------------------------------------------------|
| `nch plot ff --stop`                     | `--stop` takes no subject                                           |
| `nch plot --frames heat`                 | `--frames` goes with `--file`                                       |
| `nch plot --file --start`                | `--start` does not go with `--file`                                 |
| `nch climbs --rename X`                  | `--rename` goes with `--edit NAME`                                  |
| `nch climbs --edit X`                    | `--edit` needs one of `--rename NEW`, `--auto`, `--retire`, `--unretire` |
| `nch climbs --edit X --auto --retire`    | `--auto` and `--retire` cannot be used together                     |
| `nch climbs --names x --within --also`   | `--within` and `--also` cannot be used together                     |
| `nch climbs --select`                    | `--select` goes with criteria or `--all`                            |
| `nch climbs --edit X --retire --delete`  | `--edit` and `--delete` cannot be used together                     |
| `nch climbs --invert`                    | `--invert` goes with criteria                                       |

The rules: an option no mode asked for allows: "goes with" the required options of the modes that allow it ("criteria"
for a group); an option the one mode asked for does not allow: "does not go with" that mode's required options; two
modes asked for: "cannot be used together"; a group broken: as the group says.  The wording is generated, so it is the
same in every command.  The hand-written hints are lost (climbs' "the climbs are never deleted one at a time (to hide
one: `--edit NAME --retire`)"): the help of the option says that already.  (Decided: one sentence.)

### 4. Where the code goes

`core/complete.nim` (completion) reads a command's `ArgsDoc` (`core/optdoc.nim`), and `core/` cannot import the `util/args`
package.  So the modes as read (the structure the lines come to), the reader of the lines and the matcher live in `core/`
(`core/modes.nim`, beside `optdoc.nim`), and `ArgsDoc` carries the modes; `util/args` uses them to parse and `core/complete`
to complete.  One matcher says what fits, for the parse, the messages and the completion: they cannot disagree.

### 5. What is made from the modes

* **the synopsis**: `usage:` and one line a mode, each `nch COMMAND ` and the line as written; `[--db PATH] [--user
  NAME]` once, on the first (today it is on some lines and not others).  A mode for programs only (plot's `--worker`) is
  marked `hidden` and left out of the synopsis; its options stay in the list.  
* **completion**: only the options of the modes still possible given what is typed (after `nch climbs --edit X`, the four
  changes; after `nch plot --stop`, no subject and no `--frames`), and not an option already typed (unless a list).  The
  values are completed as now, by the option's `completion`.
* **the help**: an option's help stays on its `Opt` (the option list is made from the spec, as now); the introduction and
  the notes (the numbered steps of a search) stay prose, by hand.  A mode may have a one-line summary, shown beside its
  line in the synopsis (decided: yes):

  ```
  usage: nch climbs [-v] [--everyone]                                         the climbs selection
         nch climbs --edit NAME (--rename NEW | --auto | --retire | --unretire)  change one climb
  ```
* `CRITERIA` in a synopsis: the usage already explains it (climbs, activities); a line under the options may be generated
  from the group ("CRITERIA: any of `--names`, `--ridden`, ...").

## The two commands worked out

### plot (and map and calendar: the web modes are shared)

`web/webopts.nim` gives the modes of every view, `WebKind` being the enum, the view's own options passed in:

```nim
func webModes*(view, file, worker: string): array[WebKind, Mode] =
  [
    wkServe: mode(fmt"{view} [--start] [--port N] [--new-token]"),
    wkFile: mode(fmt"{view} --file {file}"),
    wkWorker: mode(fmt"{view} --worker {worker}", hidden = true),
    wkStop: mode"--stop [--port N]",
  ]

# plot
modes: webModes(
  "[SUBJECT] [--after DAY] [--before DAY]",
  file = "[--frames FRAME...]",
  worker = "[--frame FRAME] [--activity N]",   # --activity needs --frame, on its Opt
)
```

The synopsis then:

```
usage: nch [--db PATH] [--user NAME] plot [SUBJECT] [--after DAY] [--before DAY] [--start] [--port N] [--new-token]
       nch plot [SUBJECT] [--after DAY] [--before DAY] --file [--frames FRAME...]
       nch plot --stop [--port N]
```

`webMode` (the 25 lines of checks) goes; `WebArgs` stays as the fields that the options fill, and a `func webParams(kind,
args): WebMode` builds the variant, no checks.  Plot's `finish` keeps `--after` before `--before` and nothing else;
`--activity`'s number is read in its `apply` (it is a text read in `finish` today: parse, don't validate).
`--stop` with a subject, the known bug, is refused by the grammar.

### climbs

The modes as in section 1, with `groups: [("CRITERIA", ["--names", "--ridden", "--from", "--near", "--categories"])]`
and `--radius` `needs` `--from` or `--near`.  `finish(mode, raw)` becomes a `case` over the mode building the params
(about 30 lines, from 80); `stepProblem` goes (every rule in it is now in the lines: `--select` only in `cmFound` and
`cmAll`, `--also` only in `cmFound`, `[--within | --also]`, no `--within` in `cmAll`).  `cmFound` and `cmAll` both give
`caList` with `lkFound`, as now.  Activities will share the step options and so the same pieces of lines; the shared
words (`[--within | --also] [--select]`) come from `subject/steps.nim` as text, as `stepOptions` does now.

What changes for the person typing:

* `nch climbs --all --names x` is refused (`--names` does not go with `--all`): `--all` is the criterion that keeps
  everything, and with others it meant nothing (it was ignored).  (Decided: refused.)
* everything else that was refused is still refused, with the generated wording; what was accepted silently (the
  repeats, plot's `--stop` with a subject) is refused.

## The steps

1. `core/modes.nim`: the grammar (`mode"..."`, read by a pure function, with tests of its own), the matching, the
   messages; `ArgsDoc` carries the modes; `util/args`: at most once, `needs`, `Spec` gets `modes` and `groups`,
   `parseCommand` gives `finish(mode, raw)`; `core/complete` offers by mode.  A spec with no
   modes keeps today's behaviour, for the time of the migration only.  The synopsis made from the modes.  Tests: the
   lines of every converted command read, name only its options and metavars, no two modes overlap, every option is in
   some mode.
2. the views: `webModes`, then plot, map, calendar (one commit: they share `webopts`).
3. climbs (with `subject/steps.nim`'s pieces).
4. the others, one commit each (activities is the large one: `--delete`, `--rename`, `latest`, `previous`; ff, tags,
   landmarks, users, import, fit, cache, db, log, names, packages); then a spec must have modes (the empty case deleted).

## Decided (the author, 2026-11-30: all as recommended)

1. **The lines are the declaration**, read by a small grammar; not modes as data.
2. **A list option given twice is one list**; a single-value option or a flag given twice is refused.
3. **`--all` with criteria is refused in climbs**, as `nch activities` already refuses it.
4. **A command line that fits no mode gets one sentence**, as in the table.
5. **`--worker` is hidden** from the synopsis; its options stay in the list.
6. **Each mode has a one-line summary**, shown beside its line in the synopsis.
