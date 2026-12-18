
this is a gui-related idea that applies particularly to nch summary.

the idea is in several parts.  first, that there's a "cursor" that
moves around the window with the arrow keys.  the "cursor" is at the
level of logical items, not character.  and the arrow keys also
control scroll, it will appear to the user as though the scroll is
acting so that the cursor stays within the console as it moves around
the virtual page.  the cursor will have it's own style (eg a yellow
background, like a highlighter, or an underline, like a link).

next, hitting return will trigger various actins depending on teh
current target for the cursor.  at the moment i can think of two:

- when a subject is selected that is of a different type to the
  current summary subject we will switch views to that subject.  so,
  for example, we may be looking at activities and we select a climb
  with teh cursor.  hitting return will change the display to "nch
  summary climbs" with that climb selected.

- when a table column label is selected, we will sort on that column.

i am concerned that this may be too complex / ambitious.  both iun
that it may make the interface too coimplex, and in that it may
over-complicate the code.  maybe we need a new branch to develop this
on, and some careful design beforehand?


## design (claude)

the window already has a cursor: the focus.  Tab and Shift-Tab move
it from section header to section header, the window follows it, it
has a style, and Enter acts on it (folds).  so this is one mechanism
grown, not a second one: the focus becomes a cursor that moves as in
a spreadsheet, from cell to cell of the text's tables and from header
to header of its sections, and Enter does what the place it is on
says.

| the cursor on | Enter |
|---|---|
| a section header | the next of the section's states (below) |
| a cell naming a thing of a subject (a climb in a ride's efforts) | that thing's summary, pushed on a stack |
| a table heading | sort by that column (asc, desc on a second Enter) |
| any other cell | nothing (for now) |

### positions and targets

two things, kept apart: where the cursor can be (its **positions**),
and what Enter does there (its **targets**).

**positions** are the cells of the text's tables (the headings'
cells too) and the sections' headers (each a row of one cell).  a
line of text is not a position: it is wrapped, never wider than the
window, so the arrows lose nothing by scrolling over it.  positions
need nothing carried: a table's rows are known from its layout and
its columns from its drawn lines (below).

**targets** belong to a whole row, a whole column or a header, so
they are carried by tables and sections, not by pieces of text; a
cell's target comes from its row and its column:

| target | carried by | where Enter finds it |
|---|---|---|
| a thing (a climb in the efforts) | a table: its subject, the column that names the thing, and each row's thing | a cell of that column |
| a sort key | a table: each column's key, if it has one | the column's heading |
| a section | the section (the window knows these already) | its header |

a table says, beside its lines, what its rows and columns are; it is
never read back from what is shown (a name cut short or numbered, an
activity's start time, a climb renamed since).  the id in a thing is
internal, never shown or typed; core knows no domain, so a thing is a
subject's name and an id, which the summary resolves through
`subject/subjects` when Enter is pressed.  printed output (a pipe,
`--no-window`, `--no-style`) ignores the targets.

rejected: a target on each span (`Span.target`): about 15 places in
`line`, `tabular` and `markup` build a span anew from its text and
styles (wrapping, cells, truncating, drawing), and each would drop
the target silently.  a target as a style (`<to-climbs-123 ...>`):
data in a style's name, past the compile-time check, an id in text.
the targets of running text (a place named in a sentence) are not
needed; if they are one day, a span target can be added then.

#### the path a table takes, and what changes

* **the layout keeps the rows already**: `tabular.ruledRows` gives
  each line with the row it shows (-1 the headings and the rule; a
  row wrapped over several lines repeats its number).  `ruled`, which
  most callers use, throws the number away.
* **the columns are found in the drawn line**, not carried: a
  column's start moves when the window widens the gaps (`tableOf`'s
  spring), and the window already finds the first column's end by its
  gap (`window.firstGap`, the `fill` spans).  the same walk gives
  every column's start and end (the cells' positions), so nothing
  about columns needs carrying but their targets (the keys, the
  column naming the thing), by column number.  a cell wrapped over
  several lines is one position, at its first line.
* **the window's text, `Laid`**, has a seq per line beside `lines`
  (`heading`, `frozen`, `tableWidth`), each kept in step by `&` and
  `folded`.  a fourth (each line's table row) would be one more to
  keep in step: first make `Laid` a seq of line records (the line,
  its heading, frozen columns, table width, row), and the tables'
  targets beside it.  that is worth doing on its own: three parallel
  seqs are already a place for a mistake.
* **`tableOf` takes lines**: it would take `RuledLine`s (and the
  table's targets), from its seven callers: the summary's `layout`,
  `pager.laidOf` (the listings, through `Tabled`), `sectors`'
  `kindcommand`, `settings`, `head`, `introspect`.  those with no
  targets give none.
* **a summary section gives `seq[Line]`** (`ReadSection`), markup
  read back into pieces by `blocks`: there is nowhere to put a
  table's targets without putting ids in text.  so a section gives a
  block of its own type: text lines, blank lines, and tables (their
  lines and their targets), which `blocks` today makes by reading the
  markup.  seven sections contribute (`activities`, `climbs`,
  `segments`, `bests`, `sectors`, two in `ff`): each changes how it
  hands over what it writes, not what it writes.
* **a listing's `Tabled`** has its table as lines: it gains the
  table's targets.  sorting needs more than targets (the window must
  ask the command for the table again, in another order): that is in
  "sorting by a heading", step 4.

### the keys

as in a spreadsheet; the window follows the cursor.

* **← →** move a cell along the row.  the window scrolls sideways to
  keep the cell in sight, the first column staying put as now (in a
  wide table, a better step than the fixed 8 columns).  at the end of
  a row they stop; they never leave the page (lynx's ← went back,
  which was easy to do by mistake).  on a header (one cell) they
  scroll sideways, as now.
* **↑ ↓** move to the cell of the same column in the row above or
  below (a heading's cell included).  past the edge of a table, to
  the nearest position that way (a header, the next table's cell
  nearest the column); where there is none in sight (text), the
  window scrolls a line instead, so text is still read with the
  arrows.
* **j k h l**, and space, PgUp, PgDn, Home, End, stay plain
  scrolling: they move the window, not the cursor, but the cursor is
  pushed along by the window's edge (to the nearest position still in
  sight) when it would leave it.  so the cursor is always on the
  screen, and Enter never acts on something unseen; a page key leaves
  it at the edge of the new page.
* **Tab, Shift-Tab** keep moving from section header to header.
* **Enter** acts on the cell's target (the table above).
* **Esc, Backspace** go back one level of the stack; at the bottom,
  Esc quits (as now).  **q** quits from anywhere.
* n, p, -, +, ? as now.

the arrows are the part most likely to need changing, so what a key
does stays one table (`window.moveOf`) and the alternative (arrows
scroll as now, Tab and Shift-Tab step through every target) is a
small change of it.  the positions are worked out from the text the
window shows (folded, laid out for its width), so a move is a pure
function of the position, the move and the text, as `moved` is now.

### the cursor's look

it must be seen without colour (the focus today is not, which does
for a header but not for a cursor): reverse video, or the theme's
`focus` with a reverse fallback when there is no colour.

it marks a cell, and in a wide table the row is easily lost, so the
cell's row is marked too, more faintly (a band in colour; without
colour, the cell in reverse and the row's brackets, as a selected
row has).

### the stack

Enter on a thing of another subject (or the same subject: a ride
named in another ride's section, should one ever be) opens that
thing's summary on a stack held in memory.  the stored selection is
not changed (the selection package: "a view shows the selection as it
is when the view is made").  going back restores the position, the
folds and the cursor.  the status line shows the path:
`activities › Farellones₂`.

open: in a pushed summary, what do `n` and `p` page through?  only
that thing, or that subject's selection with the thing in it (and
when it is not in the selection)?

### a section's three states

a section is no longer folded or unfolded but one of:

| state | shows |
|---|---|
| folded | its headline (counts, medals) |
| selected | the headline and the rows of selected things |
| all | every row, the selected in the selection's colour |

Enter on the header steps through them (folded, selected, all,
folded); `-` folds all, `+` opens all.  the state is kept by section
name from thing to thing, as folding is now.  details:

* a section with no selected rows skips "selected" (no empty table).
* "selected" is per table: in the efforts section, each kind's table
  its own selection (the climbs selection, the segments selection).
* the first state shown: "selected", or "all" when nothing in the
  section is selected.
* a section with no table has two states, as now.

this replaces a recorded rule: `summary/blocks.nim` ("the selection
orders what is shown: the selected climbs come first") and the
efforts section ("the selected first").  its reason was to put what
was chosen in sight; the "selected" state does that better, and
"selected first" would fight with sorting by a column.  so in "all"
the rows are in their natural order (or the column's).

### sorting by a heading

* **start with the listings** (`nch activities`, `nch climbs`,
  `nch segments`): there a column and its `--sort` key come from one
  declaration (`subject/values.nim`), so Enter on a heading is the
  query run again with that key; a second Enter reverses it.  the
  database sorts.
* row groups (rides that overlap, near copies of a sector) are shown
  only in the default order of a duplicates report; sorting drops
  them, as `--sort` does now.
* the summary's tables after, only if one turns out long enough to
  want it (the efforts on a climb).  there the cells are formatted
  text (`63.7km`), so either the section is read again with an order
  (sql; every sortable section takes part) or each cell carries a
  value to sort by (the view sorts; generic).  to decide then.

### steps

each useful alone, `main` working after each:

0. `Laid` as a seq of line records, each table line with its row
   (`tableOf` takes `RuledLine`s); no change seen.
1. the focus becomes the cursor, moving over every position (cells
   and headers) as above; the only targets the section headers.  the
   cursor visible without colour.
2. the three states of a section (the rule above replaced).
3. tables carry their targets (a summary section gives a block, not
   markup); things as targets: Enter pushes their summary; Esc and
   Backspace go back; the path in the status line.
4. headings as targets in the listings: sort.
5. (maybe) sorting in the summary's tables; days as targets in the
   calendar (Enter: that day's ride), which would answer the open
   question of the calendar in the window.

### status (2026-12-17)

* step 0 done: commit 9689fdaf (`Laid` as line records, each table
  line with its row; nothing seen changed).
* step 1 done (2026-12-17), as decided below: 04c43eab (the
  selection's `*`), 6f4738b9 (the columns kept for the cursor without
  colour), ff6088e8 (the cursor).  then the text as shown is kept
  (`Showing`, made again only on a fold or a resize; the cursor is
  drawn on a page, never kept in the text), and as markup the cursor
  is `<cursor ...>` (a cell between the `|`).
* step 2 done (2026-12-17): eb323693 (the efforts and models in their
  own order, printed every row), 73a24aca (the three states).  as
  decided: the layout lays out a section's selected rows alone (not
  the window hiding rows); the marks are `+` (folded), `o` (the
  selected), `-` (all), for what Enter does next; `o` only for a
  section with some rows selected and some not.  a change of state
  sends the cursor to its section's header.
* step 3 done (2026-12-17): 89d119c6 (a section gives its block, its
  tables knowing their things), 12214fd5 (Enter opens, the stack),
  b15c9fbd (amended: the scope of a jump).  decided: every summary is
  one a command shows.  `nch summary [SUBJECT] [--all]` pages through
  the selection, or every thing in the subject's own order; Enter on
  a name opens that thing among the selection of its kind if its
  section shows `o` (`nch summary climbs`), among all if `-` (`nch
  summary climbs --all`); nothing in the summary jumped from limits
  the pages of the one jumped to; jumping never changes the selection
  (that way is a can of worms).  so `o` is offered by every section
  whose rows can be selected, even when all or none are; sections
  open on `o`, or on `-` in the summary of `--all`.  a cell that opens
  is in the theme's `link` (underlined); the status line's path says
  the scope (`activities › climbs --all`).
* next: step 4, sorting, in `nch summary` (not the listings):
  `--sort KEY` and `--reverse` order the pages (the things), never the
  rows of the tables inside a page, which keep their default order.
  the keys are the subject's own (a climb's gain, length, ...) and its
  places without a context (`all`, `12m`); the `..` places need a ride
  and are dropped.  correction: `all` and `12m` are places of one
  ride's effort too, so no place sorts pages.
* decided for step 4: `nch summary [SUBJECT] [--all] [--sort KEY...]
  [--reverse]`, the subject's own keys (one declaration with `nch
  climbs --sort`), none-valued last either way.  in the window only a
  heading that is a key of the subject its names open sorts (2a: no
  sorting on what a jump cannot honour; sorting on a ranking is not
  that useful), and a jump from a sorted table opens the summary with
  that `--sort`.  styles: `jump` (was `link`) for a name that opens,
  `sort` for a heading that sorts, the arrow (`↓`/`↑`) as text.
  `cat` does not sort.  Enter on a sorted heading swaps its two ways
  (no third state: the table's own order is that of a column).  the
  exception: `time` (an effort's) sorts though no jump can honour it,
  being interesting and the efforts tables' own order; a jump from a
  table sorted by it opens in the default order.  `--reverse` only
  with `--sort`.
* step 4 done (2026-12-17): a1a2433d (`--sort`, `--reverse`),
  c345ce57 (`link` → `jump`), bb65b426 (headings sort in the window, a
  jump keeps the order).  `Folds` became `Choices` (the tables' orders
  too); a table's order is kept by its name (section/subject) from
  thing to thing, like a section's state.

### decided for step 1 (2026-12-17)

* **without colour** (`dwPlain`: NO_COLOR, a dumb terminal, a pipe),
  the stand-ins change:
  * **the selection is a `*` before it** (a space before what is not
    selected, in a table), in place of brackets, everywhere: a row, a
    count (`done: *1,106 of 1,124 activities`), a calendar's day
    (`*17`).
  * **the cursor is in brackets**, `[...]`, round its cell's whole
    width, padding included (`[  63.7km]`), so the text never moves.
  * so a table reserves **two columns at the left** of every row (the
    `*`, then the first column's `[`), **one at the right** (the last
    column's `]`), and its gaps are **at least two spaces** (a `]`
    and the next cell never touch).
  * lines of text are **two columns in** too, so that they line up
    with the tables (a section's header is a position:
    `[▾ efforts] 12`).
  * printed and piped output is laid out the same (the cursor's
    columns unused), as the window would show it.
* **in colour** nothing changes for the selection (blue, no `*`); the
  cursor is a `cursor` style in the themes (reverse), in place of
  `focus`.
* **the cell alone is marked**, not its row; a row mark only if the
  row is lost in practice ("the cursor's look" above is superseded).
* **on the next thing** (`n`, `p`) the cursor is at the first position
  in sight, the window at the top; the folds are kept by name.
* the window opens with the cursor on the first position in sight; ↑
  ↓ in text order (↓ from held headings to the first row shown; ↑
  from the first row shown to the row above, scrolling); Tab and
  Shift-Tab to the next or previous header from wherever the cursor
  is; Enter on a cell does nothing yet.
* the order of the work: the selection's `*` (and the reserved
  columns), then the cursor.


## fixes / corrections / oversights

* sort climb efforts by gain and drop sorting by time (which was an
  exception anyway)

* hitting return in a sortable column is equivalent to hitting return
  in the header (unless the column is jumpable, in which case jumping
  "wins").

* drop the arrows on the sorted column but add a <sorted ...> style.

* change "o" to "=" and change order to +-= (so + when closed to say
  expand, - and = indicatingprogressively more data shown and - to
  shrink; pressing = does nothing)

* somehow mark "where we came from" (add a <source ...> style).

* in efforts, sorting by ranking is important, even if it doesn't
  carry through.

* "without colour, the cursor's ] on a section header overwrites the
  space after the name ([o efforts]4:)" - so add a space.

* names that are wider than the console don't scroll because they're a
  single cell.

* tags can't scroll

* spaces aren't spread correctly in tags (cusror includes spaces,
  selected does not).

* needs a style for -=+

### decided for the fixes (2026-12-18)

* 7, 12: a space after a header's name without colour (the cursor's
  `]`); the markers `+ - =` in a style `fold`.
* 10: `sort`, `jump` and the cursor span the whole cell, padding too.
* 2: Enter on a cell of a column that sorts sorts as on its heading (a
  name that opens opens); the cursor follows its row.
* 4: `+` folded, `-` the selected, `=` all; Enter steps `+ - =`; the
  keys `+` and `-` open and close every section a step; `=` nothing.
* 1, 6, 3: a ride's efforts sort by name, length, gain, gradient (not
  time: `gain` is the way back); a climb's efforts by the four places
  and the ride (not time: `all` is the way back), a place opening in
  the default order; the sorted heading in a style `sorted`, no arrows.
* 5: the row of the thing jumped from in a style `source`.
* 8, 9: → and `l` scroll through a cell, or a line of text, wider than
  the window.
* done (2026-12-18): f18f8025 (7, 12), 1ae2b42a (10), 1e62a701 (2),
  8a835699 (4), 61fc2c31 (1, 6, 3), 4c0a0af4 (5), 0927af5c (8, 9).
