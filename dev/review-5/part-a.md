# part A: nch, introspect, completion, settings, core (with modes), ui, util, text, themes, bundle (status: done)

## findings (most important first)

### A1. "A list given twice is one list" is left to each option's `applyList`: `ff --tags` keeps only the last; "needs a value" is written by hand seven times
`src/nimchoo/packages/util/args/args.nim:199-217` (the walk), `packages/util/args/package.nim:17` and `args.nim:14-15` (the
promise), `packages/editable/editable.nim:219-227` (outside my part).
The walk calls `o.applyList(p, name, values)` once for each time a list option appears; nothing joins the occurrences:
```nim
if seen.typed.options.anyIt(it[0] == k):
  if o.arity != aList:
    return refuse(~"`{name}` is given twice")
...
let why = o.applyList(p, name, values)
```
Whether the second occurrence adds to the first is up to each `applyList`.  Most append (`tags`, `map`, `plot`, `climbs`),
but the editable attributes replace: `p.draft.field = x`.  Scenario: `nch ff --edit m --tags sport:cycling --tags 'bike:*'`
keeps only `bike:*`, and `--tags a --tags` clears the patterns, though the usage says a list given twice is one list
(a bug, in `editable`).  The same gap shows for an empty list: the walk refuses a missing value for `aOne`
(`` `--x` needs a value ``) but passes `@[]` to `applyList`, so the refusal is written by hand, each time in its own
words: `map/params.nim:40` and `plot/params.nim:62` ("needs at least one frame", the same function twice), `tags/params.nim:67,77`
("needs a tag"), `climbs/params.nim:118,125` ("needs at least one category"), `activities/criteria.nim:156`
("needs at least one word"), `cache/params.nim:26`, `editable.nim:100`; and `ff --tags` alone has to mean "none" on purpose.
Rule: one fact, one place; a missing abstraction.
Fix: the walk gathers the values of every occurrence and calls `applyList` once, after the walk; and whether a list may be
empty belongs to the option's arity (`aList` one or more, refused by the walk with the `aOne` wording; a separate
`aListOrNone` for `ff --tags`, which also lets the usage say so).  Then the hand-written checks go.
Confidence: confirmed (the walk and `editable.nim` read; the effect on `ff` not run).

### A2. A theme's shade errors say "line 0:" and carry `line: some(0)`
`src/nimchoo/core/theme.nim:410,413,420,423`, `core/errors.nim:112-127`.
The checks on a shade's stops run after the file is read and know no line, but call the overload that takes one:
```nim
raiseTheme(fmt"the stops of {shade} run from {shade}-0 to {shade}-1", 0)
```
`raiseTheme(msg, line)` writes `"line " & $line & ": " & msg` and `line: some(line)`.  Scenario: a theme in
`system/themes/` with `fitness-0 fg=#000000` and no `fitness-1`: every command warns "warning: the theme mine: line 0: the
stops of fitness run from fitness-0 to fitness-1 (using the built-in dark)".  `ThemeError.line` is documented as "1-based
... if known": `some(0)` is the sentinel the `Option` was there to avoid.
Fix: `raiseTheme(msg)` (the overload without a line) at the four calls; or remember the line of each stop and give it.
A test: a theme with one stop gives a message with no "line 0".  Confidence: confirmed.

### A3. Hand-written hints are still there, against dev/parser.md, and climbs' hint repeats its edit mode
`src/nimchoo/packages/util/args/args.nim:96-97,266-269` (`Spec.hint`), used by `climbs/params.nim:273`, `user/params.nim:169`,
`names/params.nim:188`.  dev/parser.md, section 6: "The wording is generated, so it is the same in every command;
hand-written hints are dropped (the help says them)."  The three commands with no positional still add their own words
to "unexpected argument X":
```nim
~" (to change a climb: `--edit {arg} --rename NEW`, `--auto`, `--retire` or `--unretire`)"
```
That list is the climbs edit mode (`climbs/params.nim:151`: `--edit NAME (--rename NEW | --auto | --retire |
--unretire)`) written a second time.  If an action is added to the mode the hint goes stale; the modes already generate
"`--edit` needs one of ..." for the same mistake.
Fix: delete `Spec.hint` and the three hints (a word with no positional gets the walk's plain message), or, if a hint is
wanted, make it from the modes (the keys of the modes that take a NAME).  Confidence: confirmed.

### A4. Which of `--db` and `--user` a command reads is said in its synopsis and checked by hand in two commands; the others ignore them silently
`src/nimchoo/packages/util/args/usage.nim:46-48` (`dbAndUser`, `dbOnly`), every `usageOf(commandName, dbOnly | dbAndUser | "", ...)`,
`packages/user/command.nim:93`, `packages/names/command.nim:90` (outside my part), `src/nch.nim:107`.
The synopsis says `nch [--db PATH] db ...` and `nch fit ...` (no options before), but nothing holds a command to it:
`users` and `landmarks` refuse `--user` with code of their own; `nch --user ann db`, `nch --db x.db fit ride.fit`,
`nch --user ann log` and `nch --user ann cache` run and ignore the option without a word.  The text `[--db PATH] [--user
NAME]` is also written three times by hand (the two constants and nch's own synopsis), apart from the head spec's
`metavar`s.  dev/parser.md chose this ("built so, not with a field of `CommandDecl`: the usage is made in the command, which
does not see its declaration"); the cost is the two hand checks and the silent cases.
Fix: an enum on `CommandDecl` (`hoNone`, `hoDb`, `hoDbAndUser`); `nch.nim` refuses an option before the command that the
command does not read (one message for all), and the synopsis's head is made from the head spec for that enum (the
command can be given its own value through its `commandName` module, as it is given `commandName`).
Confidence: confirmed (grep of the commands for `g.user`/`g.dbPath`).

### A5. A command line is walked three times, in three ways
`src/nimchoo/packages/util/args/args.nim:160-270` (`walk`, which parses), `core/modes.nim:716-742` (`typedOf`: what the web server
matches an address with, `web/request.nim:230`), `core/complete.nim:104-134` (`scan`) and `:178-195` (the head walk).
Each decides on its own what a word after an option is.  They already differ: the walk ends a list (and an optional value)
at any word that `startsWith("-")`, `typedOf` and `scan` at an `isOptionWord` (`len > 1`), so a lone `-` is a positional to
the parser and a list value to the other two; `scan` adds an option given twice twice, `typedOf` once.  dev/parser.md's point
in matching an address with the modes was that the server refuses what the worker would refuse; that holds only while
`typedOf` and `walk` agree.
Fix: one function that reads words into what they are (option with its values, positional), returned with the `Typed`;
the walk applies it, `typedOf` is it, and `scan` uses it on the words done (keeping only its "what is the word being typed"
step).  Confidence: confirmed (by reading; no present case beyond `-` found).

### A6. The grammar of a mode line is read twice: `core/modes` and `util/args/usage`
`src/nimchoo/core/modes.nim:87-198` (`tokens`, `Reader`, `readSeq`) and `packages/util/args/usage.nim:65-78` (`words`, `named`),
used by `whereLines` and `groupsOf` (`usage.nim:80-109,196-236`).  The usage finds the pieces a line names and the options a
piece writes by stripping `[ ] ( ) |` and splitting on spaces; `named` does not strip `|` while `words` does.  The parsed
`Term`s in `modes` already hold both facts.
Fix: `modes` exports what the usage needs from the terms (`piecesNamed(line)`, `optionsOf(piece)`), and `usage` stops
reading the text.  Confidence: confirmed.

### A7. A SpatiaLite index's base table is found twice
`src/nimchoo/core/access.nim:64-74` (`baseTable`) and `core/ownership.nim:131-143` (`ownerOf`): each strips `idx_` and
looks for the longest owned table name that prefixes the rest, in a loop of its own.  If the index naming changes (a
`_node` suffix rule, a quoted name), one will be fixed and not the other.
Fix: `ownership.baseTable(table, owners)` used by `ownerOf` and by `Access`.  Confidence: confirmed.

### A8. CLAUDE.md does not describe the modes; the `args` module header predates them
`CLAUDE.md` ("where things are" lists the `core/` modules without `modes.nim` or `unitfix.nim`; "options describe
themselves" says the option list is made from the descriptions and `parseArgs` gives a `Parsed[T]`, and says nothing of
modes: that every command declares its modes, that the synopsis, completion and a page's address come from them, that
`finish` is given the mode).  `src/nimchoo/packages/util/args/args.nim:1-4` still says "`parseOptions` does the walking"
(`parseOptions` is now used only by tests; `parseModes` is the parser), and its list of builders (`package.nim:3-4`) leaves
out `optionalValue`.
Fix: a line in CLAUDE.md's general structure (modes, dev/parser.md, `core/modes`), `modes.nim` and `unitfix.nim` in the
`core/` list; the module header rewritten from `package.nim`'s (which is current), or cut to point at it.
Confidence: confirmed (grep).

### A9. `nch packages --help` describes `--graph NAME`, which is not how it is typed
`src/nimchoo/introspect.nim:110` ("the tree of what package NAME depends on"), `:117` ("(with `--graph NAME`) the tree of what
depends on NAME instead").  The mode is `PACKAGE --graph [--reverse]` (`introspect.nim:65`): `--graph` is a flag and the
package is the positional, called `PACKAGE` in the synopsis.  Written before the modes.
Fix: "the tree of what PACKAGE depends on ..." and "the tree of what depends on PACKAGE instead" (the "(with ...)" goes:
the synopsis says it).  Confidence: confirmed.

### A10. `Opt` keeps sentinels the fourth review asked to remove (A2, A10 there)
`src/nimchoo/packages/util/args/args.nim:73` (`metavar: string`, "" for a flag; `doc` turns it into the `Option` the
`OptDoc` has), `:76-81` (`unit: string`, "" for "wants no unit", beside `addUnit` nil for "the plain way"), `:507-522`
(`custom(..., takes: bool, ...)`, turned into `aOne`/`aFlag`: an arity spelt as a bool, so `nch.nim` and `introspect.nim`
write `custom(..., false, "", body = fine)` for a flag).  And `core/globals.nim:41-42,57-62,122-127`: `width` 0 means
"no wrap" to `tell` and "120" to `textWidth`, two meanings of one sentinel (only tests have 0: `nch` fills it from
`helpWidth`, never 0).
Fix: `metavar: Option[string]`, `unit: Option[(string, AddUnit)]`; `custom` takes an `Arity` (or two templates); `width`
always filled (tests too) or `Option[int]` with one meaning.  Confidence: confirmed.

### A11. `except Exception` round `moveFile`, still twice (the fourth review's A12)
`src/nimchoo/core/logfile.nim:160` and `packages/util/atomic/atomic.nim:35`.  CLAUDE.md allows `except Exception` only at the
top of a thread or server loop.  Fix as proposed then: one `moveFileOr` in `util/atomic` (the one place, said so); `core`
cannot import a package, so `rotate` either moves to a package or `core` gets the wrapper.  Confidence: confirmed.

### A12. Small, each confirmed
* `core/registry.nim:206` (`builtinCommands = ["packages"]`) and `src/nch.nim:22` (`@[packagesCommand]`): the commands `nch`
  provides, listed twice.  The registry check could be given `nch`'s list (or the decl's name).
* `src/nch.nim:172`: `if name != "log"` (a package's command named in the dispatcher); a field of `CommandDecl` (`logged`)
  would say it where `log` is declared.
* `packages/ui/package.nim:6`: "Nine" styles; `line.baseStyles` has ten (the list under it names ten).  `:35`:
  "(`theme.messageStyles`)": it is `line.messageStyles`.  `core/line.nim:26`: "backticks round it do (`text`, ...)": `text`
  adds none; `plainText` does.
* `core/modes.nim:481,494`: `least` is computed and then `discard`ed.
* `src/nimchoo/settings.nim:172`: `row("offline", "yes (`--offline`)")` is `plain`: the backticks are printed as they are,
  not as `code`.  `:182`: "off (NCH_LOG is empty)" is also what is said when neither `$HOME` nor `$XDG_STATE_HOME` is set
  (`logPath` gives none then too).  `:61`: `st.userName & (... " (" & notes.join("; ") & ")" ...)` in a file that imports
  `strformat`.
* `core/complete.nim:137-141,157`: the `grammar.isNone` branches cannot run (`scan` is only given commands, and every command
  has modes, which a test checks); `:119-122`: `elif not w.isOption` then `elif w.isOption`.
* Exported for tests or nothing: `args.parseOptions` (the walk without modes: tests only), `child.Child.deadline` (used in its
  module only).

## the fourth review's open findings

* **Gone**: A1 (backticks in values), A3 (`dbPathAndSource`, the commands passed in), A4 (`listDone`, `nch packages` ends
  with it), A6 (the `packages` usage and inventory doc match, `countOf` gone), A7 (the command list is laid out by
  `optionLines`), A8 (`inventoryOf` asks `readersOf`), A9 (`g.room`, `newTerminalLive(paint)`), A11 (one wrapper, by
  characters), A13 (all its items).
* **Partly open**: A2 (`Opt.arity` is one fact now; `custom(takes: bool)` is not: A10 above), A5 (`styled(paint, ...)` gone;
  `anyStyle` stays exported for the macro, the documentation's `docLine` and tests, which is fair), A10 (`Globals`, the log,
  the errors and `OptDoc.metavar` are `Option`s; `Opt.metavar`, `Opt.unit` and `Parsed.problem`, "" for nothing, for tests,
  remain; `access`'s `caller` "" is left on purpose).
* **Still open**: A12 (`except Exception`, A11 above).

## what holds

* `core/modes` does what dev/parser.md says: lines checked against the options when the grammar is made (a `Defect` for a
  name that is not there), forms by expansion, one search (`additions`) behind fitting, completion, the overlap test and
  the messages; the message rules of section 6 are in one place and the table there is a test.
* `parseModes` keeps the order of dev/parser.md (walk, help, mode, `finish`, unit), and every command in this part
  (`packages`; `nch`'s head is not modes, as decided) is declared the same way; the page's address comes from the hidden mode.
* The styled `Line` and `~"..."` are the one currency: messages, usages, tables (`ruled`) and the live display are made of
  them, and `render`/`drawnText` share one rule for backticks (`ticked`).
* The theme reader refuses bad input with `ThemeError` (nan or zero gamma, unknown attributes, a style given twice, a
  colour from a style below); `loadTheme` falls back with a warning.  `units` refuses signs, exponents, `nan` and `inf`.
* `bundle`, `atomic`, `child`, `zip`/`gzip`, `templating`, `fold`, `version`, `warnings` and `profiling` read cleanly
  against the rules (the module-level state in `profiling` is the allowed exception); the zip readers check every offset
  before reading.
