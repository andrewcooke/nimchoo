## How the program looks: the rules of everything a person reads, and the helpers that keep them.
##
## The look is a few rules, each kept in one place (a helper, and where it can be checked, a test that refuses the next
## exception).  A new command follows them by using the helpers; it does not make its own.
##
## **Styles** (`style`, `core/line.nim`, `core/theme.nim`).  Each for one thing, named in `core/line.programStyles`
## (a name in the code is checked when it is compiled; a test checks that the built-in themes define them all):
##
## * `em`: what to read first: a title, a heading.
## * `title`: the top line of a page of the summary (a thing, or the subjects), which in a window runs to its edge in
##   it (`laidout.titled`), so that a background makes it a band.  The built-in themes leave it plain, for a theme to
##   style.
## * `hide`: the bookkeeping, what was not recorded (`-`), and the lines of a table or a tree (`│ ─ ┼ └`, wherever they
##   are: `line.lineStyle`, which what draws them puts them in).
## * `select`: the selection, and nothing else (`selectedStyle`): its rows, its days, the count of a list that is it.
## * `good`, `bad`, `warn`: what happened (done; failed or deleted; advisory), one table of words and their styles
##   (`vocabulary`), so that "failed" is `bad` wherever it appears.
## * `code`: literal text: a command, an option, a name in the program; what is between backticks, wherever it is
##   (drawn without them in colour: `line.codeStyle`; a test, `test_backticks`, refuses an option outside them).
## * `file`: the path of a file or a directory.
## * `tag`: a tag (`tags`).  Reverse video and no colour of its own, so that the style around it shows through: a tag in
##   a selected row is reverse video in the selection's colour (styles stack, each giving only what it changes).
## * `gold`, `silver`, `bronze`: the first three places of a figure (`ranks`: an effort, a best time, a ride's
##   distance).
## * `match`: what the window searched for, wherever it is in sight.
## * `cursor`: the window's cursor, on a cell or a heading (not `select`, which is the selection).
## * `jump`: a cell that the window opens (a climb's name: Enter on it shows its summary); `source`: the row of the
##   thing that the page was opened from.
## * `sort`: a heading that sorts its table (Enter on it); `sorted`: the one that it is sorted by.
## * `fold`: the mark of a section's state (`+ - =`).
## * `key`: a number written in the colour of a drawing's dots, which it explains.  It is more solid than they are, so a
##   theme may make it fainter to look the same (`gradient+key`).
## * `place`: the name of a place on a map; `ctxt`: what is there only to say where the rest is (the roads on a map);
##   `start` and `finish`: the discs on it, where the route begins and ends.
## * `alt`: every other row of a table, from its first (`line.alternated`).
## * `unit`: the units of a figure (`km` of `63.7km`, each of `4h41m`), so that the number stands out (drawn as `hide`
##   in the built-in themes).  A writer of units gives an `Amount` (`core/line`), which holds only numbers and units,
##   and is a line (`lineOf`), a value in markup, or text (`$`: a file, the log, a message in one colour).
##
## Plain text (what is in no style) is in the theme's base, the line with no name.
##
## What each looks like is the theme's (`dark.theme` and `light.theme` here; the author's in the cache's
## `system/themes/`): a rule gives only what it changes, for text in one style or in several (`alt+code`), and a value
## can be worked out from the rules above (`code.fg{v=v^2}`); a tie between rules is logged (`core/theme`).  Styled text
## in the code is `span(text, "bad")` or markup, `~"<good imported> {n} files"` (`core/markup`: read when compiled; the
## values plain text, but an `Amount`'s units in `unit`).  `tools/look.nim` shows a theme.  What is drawn on the page of
## a map is in the theme too, all of it inside the style `map` (`view/map`: `map+route`), so that a theme can say what a
## thing is there and there only; the other colours of the web pages are their own, in their templates.
##
## **Messages** (`core/globals.nim`).  Three kinds, each one line, wrapped to the window:
##
## * a failure, `failure()`: "nch CMD: ..." all in `bad`, on stderr, and the command stops;
## * a warning, `g.warn()`: "warning: ..." all in `warn`, on stderr: something went wrong or the result is incomplete,
##   and the work went on;
## * what was done, `g.done()`: "done: ..." on stdout: a verb in the past and what it acted on ("done: named 145
##   segments"), plain but for what it made, selected or dropped, in `good`, `select` or `bad`; one thing a line, so
##   that more of it (how it was done, why some was not) is in the log only (a step's `rkDetail`), and something wrong
##   with the result is a warning.
##
## Advisories (something noticed in the data: a sensor's fault) are in the log, and a command that gave any says how
## many, once, at its end, as a warning: "warning: 662 advisories, more: `nch log import advisory --last`"
## (`upkeep/step.sayAdvisories`).  A step that works through many things (an import, a delete, an upkeep) has one line,
## the same while it works and, after "done: ", when it is done (`vocabulary.progressLine`): how many of how many, then
## what it made, each count in its style above zero and `hide` at zero, joined by dots: "climbing 14/40
## activities · climbs 12 · efforts 122".  A step does not choose its own styles: it gives the counts (`Progress`).
##
## A warning or a failure is one colour: what is between backticks in it is not in `code` (`theme.messageStyles`).
## There are no notes: what is not a problem is not said (a setting is `nch --config`'s).  A test refuses "warning: "
## and "done: " written anywhere but the helpers, and a package naming another's command in its messages.
##
## **Counts and lists** (`units`).  A count has commas from 1,000 and says what it counts, singular for one:
## `counted(1113, "activity", "activities")` is "1,113 activities", `count(n)` the number alone (a test refuses commas
## written elsewhere).  A list of names is separated by commas.  The last line of a list is "done: N of TOTAL things",
## the count in `select` when what is listed is the selection (`vocabulary.countSpan`).
##
## **Numbers with units** (`units`, `interval`).  The unit follows the number with no space (`36.7km`, `+89m`, `17.8%`);
## a value that is not recorded is a dash.  Intervals in `d h m s`, no leading zero unit, the first unpadded and later
## ones two digits (`45s`, `22m05s`, `4h41m`, `2d03h07m`); seconds only under an hour.  A number in a table carries its
## unit in its cell, as it does everywhere (`63.7km`, `7.4%`, `4h41m`), and the heading is the value's name: shorter
## than a heading with the unit, and the same rule for a number whose unit varies (a duration, a size).  A list or a
## range carries its unit once, after the last number (`68,83,94,105,121%`, `115..130bpm`, `164bpm..`); `ruled` refuses
## a heading with a unit after a slash (`distance/km`).  Figures written as one have a dot between them, with no spaces
## (`4h55m·5h57m`, `+160m·3C`: `line.dotted`), as commas are in the numbers; the greatest of a kind is marked
## `⌈49.7kmh` (`line.greatest`).  What a person types is read back by `units.parseDistance` (`1.5km`, `100m`) and
## `parseTimeSpan` (`60s`, `2h30m`), which want the unit and a finite number above zero (`Distance` in metres,
## `TimeSpan` in seconds; `m` is metres in a distance and minutes in a duration: the option's kind says which).  A range
## (`40km..`, `42km~2km`, `latest~10%`) is read by `ranges`; a figure of a kind (`quantity`: a distance, a time, a
## height, a gradient, a count) is written (in a cell and as a total) and read in a range, one way for its kind.  A span
## of time as written (`2025-11`, `2025-11..2026-02`, `06:00..09:00`: `nch activities --starts`, `nch plot --days`) is
## read by `clockspans`.
##
## **Drawings** (`braille`).  A picture in text is drawn in braille, a character a cell of 2 dots across and 4 down, so
## that a line is finer than the characters and light (the profile of a ride: `altitude`); a cell with no dot is a
## space.  Colour is by the character, so every dot of a cell is in one; a figure along a drawing is shaded from a scale
## of the theme as a foreground (`gradient`, `effort`: the built-in themes give it the base's background,
## as the scale for every number, `$`, is a background).  A small number that marks without weighing is a subscript
## (`units.subscriptNumber`: a climb's among those of its name, `Farellones₃`).
##
## **A web page** takes one thing from the theme, the scale `rank`: the colours of the selection in its order (the pages
## are light, whatever the theme, so its colours are for a light page).
##
## **Tables** (`core/tabular.nim`).  Everything a command shows as its result (`nch activities`' list, the summary's
## sections, `nch packages`, `nch db`, `nch --config`): no lines, the headings in `em`, two spaces between the columns.
## The tables of the help alone: lines between the columns, a rule under the headings, the last column wrapped to the
## window.  A result is at its natural width, scrolled sideways in the window, unless its last column is prose (`nch
## packages`: what each package is for, a package's fields, the points): then that column is wrapped to the window, and
## printed, to the terminal, for sentences are not read sideways.  Every other row in the alt styles unless the table
## says otherwise (the selection's tables and those of the help).  A test refuses columns lined up any other way.
##
## **Without colour** (a pipe, `NO_COLOR`).  How a stream is drawn is one fact (`core/line.Drawing`, in its `Room` and
## its `Paint`), and what must still be seen has its stand-in when a line is drawn (`core/line.asDrawn`): a `*` before
## the selection, literal text between backticks.  What lays lines out measures them as drawn, and a table keeps its
## columns lined up (a space where a row's `*` would be).  The window's cursor is in brackets, in columns kept for them
## (`core/tabular.plainLead`, `plainMinGap`).
##
## **As markup** (`nch --no-style`, both streams), for writing a theme.  Every line is laid out as in colour, then
## written as the markup that makes it (`core/line.markupOf`, which reads back as the line): each style a theme is asked
## for, by name, where it is: a table's headings in `em`, every other row in `alt`, the gaps where room is added in
## `fill`, literal text as `<code ...>` (in a message, its backticks, as it is drawn).  It is how a stream is painted
## (`core/line.Painting`), like colour, so the window shows it as it shows anything else, with its own styles (the
## cursor, `jump`, `sort`, `fold`, the status line), each line cut at the window's edge; `--no-window` prints it.
##
## **Help** (`args/usage.nim`).  Every usage in one order (`usageOf`): the synopsis ("usage:" in `em`, the command
## lines in `code`), the introduction, the options (made from their descriptions: `args`), the notes, then sections
## under their headings, in `em`, lower case, with a colon ("commands:").
##
## The live display (`live`) redraws a block of lines in place on a terminal, and says how wide the output may be
## (`helpWidth()`, 120 when piped).
##
## **The window** (`pager`, `window`, `laidout`, `screen`).  The summary's things (`nch` alone, unless `--no-window`),
## and with `nch --window` (`-w`) a command's result that does not fit the terminal (`nch activities`' list), are shown
## in a window over it that the keys move up, down and sideways, its tables at their natural width (a table's headings
## and its first column stay; a title scrolls with the text), with a status line at the bottom (the thing's place, the
## section at the top, the rows shown, of how many, the sections below, the result's last line; `?`  the keys).  The
## keys are written once, in `bindings`, from which come what each does, the box of `?` and the table in the usage of
## `nch`: they page through the summary's things, whose sections fold or show their selected rows alone, whose tables
## sort by a heading, and whose names open another's summary, and look for a text in all of it, what is folded away too
## (`matches.Search`).  A result that fits, a window not asked for, and output to a pipe, are printed as they are.  The
## work before the result prints as usual, before the window opens.  The screen is drawn line by line from its top-left,
## never erased whole.

import ../../../core/manifest

const package* = Package(depends: @["fold"], fragments: @[])
