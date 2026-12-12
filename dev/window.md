# the window: one text, scrolled

A plan, discussed with the author and reviewed critically once.  Deleted when done (what is kept goes to HISTORY.md).

## what the author wants

* **one format** for a section: tables with headings but no lines (a space between columns), each piece as narrow as
  it can be, widened with `<fill>` when the window is wider.
* **the terminal is a window on a larger text**: the keys scroll it up and down, and left and right when the text is
  wider than the window.
* **what stays put**: the title at the top, the status line at the bottom, a table's headings at the top of the window
  while its rows are still in sight, and a table's first column at the left while the window is scrolled sideways.
* **a text is sections**, each a header and its body; a section can be folded (its headline only) and unfolded.
* **the summary pages** from one thing (a ride) to the next.
* **a status line** at the bottom: where the window is, and what is below it.
* **vertical space kept**: blank lines for readability, now that height is not short (the fitting dropped them first).
* **no alternate screen**: the last page stays when the program ends, the prompt below it.
* **the window is for results**: views (`summary`) and listings (`activities`, `climbs`), not for commands that work
  (`import`, `--delete`).  **`nch activities` first** (one table, and 1,121 rows that fit no window), then the summary,
  then the other listings; `calendar` last (a grid of days, not a table: perhaps another window, or none).

## what exists

* `core/keys`: raw input; after ESC exactly three bytes are read (the arrows), so a longer sequence (PgUp is
  ESC [ 5 ~) leaves bytes behind to be read as keys; a resize is `kkInterrupted` (`SIGWINCH`, no `SA_RESTART`).
* `summary/screen`: each page drawn with ESC [ H ESC [ 2 J (home, erase the screen), the cursor hidden.
* `ui/live`: a block redrawn in place relative to the cursor (ESC [ n A, ESC [ 2 K, ESC [ J), its writer, clock and
  size parameters, so it is tested without a terminal.
* `summary/layout`: the fitting to the height, rank by rank (`page`, about 35 lines, and its helpers); `chosen` (the
  first form that fits the width) and `naturalWidth` (used only by `chosen`); `full`.
* `summary/blocks`: a section's lines read into pieces (lines, blanks, tables), each part ranked by its styles.
* `summary/sections`: `ReadSection` gives `seq[Form]`, widest first.  Two forms in three sections: `segments`
  (efforts), `impulse` (`ff`), and the zones (`ff`: bars, or one line).  `climbs/summarysection.nim` is dead (not
  contributed; BUGS P3).
* `line.width`, `drawnWidth`, `truncated` and `ruled` count runes, not terminal columns: a wide character (an emoji, a
  CJK name from OSM) already misaligns a table.

## the design

### which commands, and when

A command that shows results gives a document; the window shows it only when the output and the input are terminals
and the document does not fit (taller or wider than the window); otherwise it is printed.  A pipe, and `nch
--no-window`, print it whole.  Printed, a document is what the window would show were it as large as the document:
nothing wrapped, nothing widened, no status line or marks.

Work a command does before its results (`nch climbs` brings the climbs and their names up to date; a place may be
downloaded) prints as now, its progress included; the window opens when the result is ready, over the screen, so
what the work printed is then in the terminal's scrollback.  Seeing it once the window is open (the lines a work
leaves: what it did, its warnings) is left until an example shows it matters.

### the document

What a window shows is a **document**: a title (none for a listing), then sections (a listing: one, its table, with
the lines said before it, `nch activities`' notes; its last line, `done: 40 of 1,121 activities`, is on the status line
while the window is open and printed under the last page when it closes).  A section has a header (the first line of its block,
which names it: `<em efforts> 12: ...`), the rest of its headline (its other `em` lines: what a folded section still
shows) and its body (lines and tables).  The summary's sections give one block each.  Rendering a document gives lines,
and for each line its section and, for a table's lines, the table it is in (for the headings that stay put).

**Widths.**  Each piece (a line, a table) is drawn at `max(its own natural width, the window's width)`: a piece that
fits is widened with `<fill>` as now; a wider one is not, and needs scrolling.  One long line does not stretch the
others.  The exception is a table whose last column is prose (`nch packages`: what each package is for, its fields, the
points): sentences are not read sideways, so that column is wrapped to the window (again when it is resized), printed
to the terminal, and the table is not widened.  The title and the status line are drawn at the window's width, so they are always seen whole.

**Tables.**  One kind for every result, the listings and the summary alike (`ruled`, unlined): headings, no lines, a
space between columns, the units in the cells (as everywhere else); only the help has lines between the columns.  The zones' bars are
a table too (zone, bar, time, share, range), so they keep everything they show now and scroll like any table.

**Width in columns.**  `drawnWidth` counts terminal columns (wide characters 2, combining marks 0; ambiguous ones such as
`▸ · … █ │` 1), and everything that measures or cuts uses it (`truncated`, `ruled`, the window's sideways cut), so
tables line up and the cut is at a column.  The table of widths is written by hand (a small table of the ranges; there
is none in the standard library).

### the window

A position: `top` (the first line of the document shown) and `left` (the first column), clamped so that the window is
never past the end.  The window has `height` rows: the title (if there is one), the lines of the document, the
status line.  A
document shorter than that is followed by blank rows, the status line still at the bottom.

**Staying put.**  When a table's headings have scrolled off the top and some of its rows are still shown, its headings
take the first row under the title.  When `left > 0`, a table's first column (its name: the start of an activity, the
climb, the model, the zone) stays at the left and the rest of the row scrolls; a line that is not in a table scrolls whole.  A line cut at
the left or the right edge is marked there (`‹`, `›` in `hide`), so it is clear which lines go on.

### the status line

The last row, in `hide`:

    3/17 · efforts · 41–80 of 112 · below: impulse, zones · ← →          ? keys
    41–80 of 1,121 · → · done: 1,121 activities; 2,350h                  ? keys

the thing's place in the selection (here, not in the title: one place), the section at the top of the window, the
lines shown and how many there are, the sections below the window (what the old line of the sections left out said),
and arrows for the directions there is more to see.  `?` shows the keys in its place until the next key.  On quit the
status line is erased and the prompt comes there.

### the keys

| key | does |
|---|---|
| up, down (also `k`, `j`) | one line |
| left, right (also `h`, `l`) | eight columns |
| space, PgDn; PgUp, `b` | a window's height |
| Home, End (also `g`, `G`) | the top, the end |
| Tab, Shift-Tab | the focus to the next, previous header; the window moves to show it |
| Enter | fold or unfold the section in focus |
| `+`, `-` | unfold all, fold all |
| `n`, `p` | the next, previous thing (the summary) |
| `?` | the keys on the status line |
| `q`, Ctrl-C, end of input | quit |

`core/keys` reads a whole escape sequence (CSI: ESC [, parameters, a final byte; SS3: ESC O and a byte), knows PgUp,
PgDn, Home and End in their variants and Shift-Tab, and gives an unknown sequence as a key that does nothing, never
as loose characters.  Ctrl-Z comes as a char (`ISIG` is off) and does nothing, as now.

### folding

Every section starts unfolded.  Folded, a section shows its header and its headline, its header marked `▸` (unfolded
`▾`).  The header in focus is drawn in a new style, `focus` (not `select`, which is the selection and nothing else),
defined in both built-in themes.  Folds are kept by section name while paging through the things.  A fold keeps the
header in focus on the same row; a resize only clamps the position (nothing wraps, so the document's lines do not
change).

### drawing

The first page prints as many lines as the window is high, so that it takes the whole screen once; after that every
page is drawn from the top-left (ESC [ H), each line written over the old and cleared to its end (ESC [ K), the screen
never erased whole (no ESC [ 2 J: some terminals copy the screen into the scrollback when it is erased).  Drawn from a
fixed place, not relative to the cursor, so a resize that re-wraps the terminal's old lines does not matter.  On quit
the last page stays, the status line erased and the prompt there.

### vertical space

Blank lines are always shown (they were the first thing the fitting dropped).  Where they go is the view's, from the
shape of the document, so that every section is spaced alike:

* one blank line before each section (between the title and the first, and between sections);
* one blank line before and after each table in a section (so a headline and its table, or two tables of efforts, are
  apart);
* a blank line a section writes itself is kept (the ride's, before its tags);
* blank lines side by side are one; none ends a section or the document; none inside a folded section (its header and
  headline, then the blank line before the next section).

The styled blank lines (`<em >`, `<tr >`, `<hide >`), which only kept a rank, go with the ranks: no section writes them.

### what goes

* `layout.page` and the ranks (`Piece.rank`, `selectedRank`, `otherRank`, `spare`, `ranks`, `unitRanks`, the passing,
  the line of the sections left out, the styled blank lines).  What stays of the old rules: blank lines side by side
  are one, none ends a section (see "vertical space").  The selected rows still come first (the sections write them
  first).
* `chosen`, `naturalWidth`, `Form`: `ReadSection` gives `seq[Line]`.
* the compact tables (`<tc ...>`, `compactRowStyle`, `Described.compact` and the like) and the headed tables with lines
  in the summary: one kind, headed without lines.  The zones' one line.
* `climbs/summarysection.nim` (and its BUGS entry).

### where it lives

The pure parts (the document, rendering, the position, staying put, the status line, what a key does) in `ui`, beside
`live` (`ui` already owns the live display), as a package of its own only if it grows too large.  The summary: read the
sections, make the document, run the window with `n`/`p` reading the next thing.

## the steps (a commit each, tests passing)

1. **Width in columns.**  `drawnWidth` and everything that measures or cuts in terminal columns.  Seen: tables with
   wide characters line up.
2. **The window, on `nch activities`.**  The document and the window in `ui`; the drawing; `core/keys` reading whole
   sequences and the new keys; vertical scrolling; the status line and `?`; the window only when the document does not
   fit.  Seen: a long listing scrolls, with a status line.
3. **Sideways scrolling, and what stays put**: the cut by columns, the edge marks, the table's headings and first
   column.  Seen: a listing wider than the window scrolls sideways, its headings and start in place.
4. **The summary in the window.**  One table kind and one form (the headed table without lines in `ruled`;
   `ReadSection` gives `seq[Line]`; the zones' bars as a table; the compact tables, `Form`, `chosen`, `naturalWidth`
   and `climbs/summarysection.nim` go); scrolling in place of the fitting (the ranks go); the vertical space; the
   title; `n`/`p`.  Perhaps two commits (the one form first).  Seen: the summary scrolls and pages.
5. **Folding**: the focus, `focus` in the themes, Enter, `+`/`-`, the folds kept across things.
6. **`nch climbs` and the other listings** (`-v`: a table of attempts under each climb).
7. **`calendar`**: to discuss.

Each step updates what describes it: the usage of `nch summary` (its intro names the keys), the module and package
docs (`activities`, `summary`, `sections`, `blocks`, `layout`, `ruled`, `ui`), the tests (`stepOf`, the sections' forms, the stdout
allow-list in `test_globals` if `screen` moves), and a HISTORY entry at the end.  The IDEAS entries "a table where
nothing can be selected always ranks after the asides" and "no scrolling" (the sections as a subject) become moot or
wrong: to ask before editing.

## decided

* the drawing: from the top-left, line by line, the screen never erased whole (above).
* `nch --no-window` (an option before the command, beside `--no-network`) and a pipe: everything, unfolded, as the
  window would show it were it as large as the text (the summary's `--full` is gone).

## to decide

* vertical space: placed by the view from the document's shape (recommended: one rule, every section alike), or written
  by each section where it wants (more freedom, and spacing that drifts from section to section).  Look at examples
  together once step 4 shows it.

## considered and left

* **`less -RSX`** over the printed text: scrolling both ways, search and a status line for nothing, but no folding,
  no paging between things, no headings or column that stay put, and a program outside ours.

## risks

* **the terminal left raw** after a crash: a Defect inside the window must still give back the input and show the
  cursor (`finally`; `panics` is off, so it runs).  SIGTERM and SIGHUP leave it raw, as now.
* **a short write** when `SIGWINCH` interrupts `stdout.write`: the frame is half drawn; draw again after a resize.
