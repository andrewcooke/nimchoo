# review: rendering and the window (2026-12-18)

a critical review of how the program turns what a command shows into
bytes on a terminal: `core/line`, `markup`, `tabular`, `theme`'s
`Paint`; `ui/window`, `pager`, `screen`; `summary/blocks`, `layout`,
`sections`; and the sections and listings that feed them.  prompted by
the work of dev/sorting.md and by `nch --no-style summary` not showing
`<fill>`.

## the pipeline as it is

```
section / listing (activity pkg)        typed values: cells, rows, things, sort keys
  │  headingsLine / rowLine             ── written as markup: <th a | b>, <select <tr x | y>>
  ▼
summary/blocks.blockOf                  ── markup read back into pieces (bkLine/bkBlank/bkTable)
  │  withThings / withSorts             ── metadata re-attached by position (the k-th table)
  ▼
summary/layout.document                 headline found by `em`, selection by `select`,
  │                                     rows reordered and filtered as markup lines
  ▼
tabular.ruledRows(room: unbounded)      ── markup read back again (cellsOf) into Cells;
  │                                        number alignment guessed from text (isNumber);
  │                                        AS MARKUP: returns the lines unlaid (no fill, em, alt)
  ▼
window.tableOf(room)                    gaps widened (`fill` springs); first column found
  │                                     by scanning for `fill`/`│` (firstGap)
  ▼
window.folded / targets / placesOf      fold marks inserted beside the `em` name;
  │                                     cells found again by scanning `fill` (or `|` as markup);
  │                                     jump/sort/sorted styled onto them; widths patched
  ▼
window.page / cut / withCursor          cursor styled (colour), bracketed (plain), or found
  │                                     by serialising markup and searching for "<cursor"
  ▼
line.asDrawn(drawing) → theme.drawn     stand-ins; as markup the whole line → one plain span
  ▼
screen.drawPage
```

the drawing (`dwColour`, `dwPlain`, `dwMarkup`) travels inside
`Room`, which is the input of *layout*.  it is named on 58 lines in 14
files (19 in `window.nim`).

## the answer to the `<fill>` question

`--no-style` is not "the same pipeline, painted differently": it is a
third pipeline chosen at layout time.

* `tabular.ruledRows` (`core/tabular.nim:355`): as markup "the table
  is not laid out: its lines are as written".  no gaps are made, so no
  `fill` exists to be shown.  nor are the headings put in `em`
  (`:308`), nor rows in `alt` (`:305`), nor a selected row's `*`
  reserved columns.
* `Room.widens` is false for markup (`core/line.nim:197`), and
  `wrapped` treats markup as unbounded (`:438`).
* so `nch --no-style activities` shows `<th start | sport | …>` and
  `<select <tr …>>`: the layout's *input* language.  a theme writer
  cannot learn from it that headings are drawn in `em`, that every
  other row is in `alt` (and so must define `alt+select`, `alt+code`,
  …), or where `fill` is.  the one stated purpose of `--no-style` is
  not met, and the text that is not a table (the status line, a line
  of text) *does* show `<fill>`: two answers to one question.
* the window's own styles (`jump`, `sort`, `sorted`, `fold`,
  `cursor`) are added only in the window (`showingOf`), never to what
  is printed: `nch --no-style --no-window summary` (41,573 lines here)
  names none of `jump`, `sort`, `fold`, `fill` or `alt` once.

the cause is a category error: *how a line will be painted* was made
a property of *the room it is laid out in*.  everything else below is
largely the same error, in other places.

## findings, ranked

1. **paint is decided before layout.**  `Drawing` is in `Room`; every
   layout function receives the painter.  markup is the extreme case
   (layout skipped), but plain also changes layout in ways that are
   *legitimate* (stand-ins take columns) and that are expressed by
   branching on the painter rather than by measuring.  cost: three
   pipelines to keep correct, `<fill>`-class bugs, and every new
   feature (the cursor, `jump`, `sort`) written three times
   (`cursorRoom`, `withCursor`, `placeOf`, `cellPlaces`, `targets`'
   `trimmed`).  the drawing is also kept three times (`Globals.drawing`,
   `Room.drawing`, `Paint.drawing`), kept equal by hand (`pager.nim:74`
   makes the room from the paint).

2. **structure is written as text and read back, twice.**  a section
   has typed cells, rows, things and sort keys; it writes them as
   markup (`headingsLine`, `rowLine`); `blockOf` parses the markup
   into pieces; `withThings`/`withSorts` re-attach the typed data *by
   the position of the table* (`summary/blocks.nim:59-79`); then
   `tabular.cellsOf` parses the cells again.  `th`, `tr`, `same`, `|`
   and `fill` are "styles" (`line.layoutStyles`) though they are
   structure, sharing a namespace and a type (`seq[StyleName]`) with
   paint.  this is the dev/sorting.md rule ("a table says, beside its
   lines, what its rows and columns are; it is never read back from
   what is shown") kept for targets but not for the table itself.

3. **layout results are rediscovered from the drawn line.**
   * the first column's end: scan for `fill` and `│ ┼`
     (`window.firstGap`).
   * the cursor's cells: scan for `fill`, or as markup for `|`
     (`cellPlaces`), skipping a lead measured from `rowIndent`.
   * a section's header and name: the first run of spans in `em`
     (`headerPlace`, `withMark`), and a section's headline in the
     summary is any line with `em` in it (`layout.nim:146`): a paint
     style used as a structural marker.
   * the cursor as markup: serialise the line with the cursor in it
     and `find("<cursor")`, then count `<`/`>` (`placeOf`).
   * which rows are selected: any span in `select`
     (`layout.isSelected`), and so whether a section is selectable.
   * after a sort, the cursor's row: the row whose *text* equals the
     old one (`window.resorted`, `:1135`): two rows alike, the wrong
     row; a thing has an id that could be used.
   * a number column: every cell's formatted text parsed by
     `isNumber` (`tabular.nim:162`), though the section knew it wrote
     a quantity.

   `fill` alone does four jobs: the gaps' spring, the cells' ends, the
   frozen column's end, and the selection's band across gaps
   (`line.merged`); a theme rule on `fill` would touch all four.

   `tabular.laidOut` knows every column's start and width when it
   makes the line; it throws them away and the window spends over a hundred
   lines getting them back (`firstGap`, `placeOf`, `headerPlace`,
   `cellPlaces`, `targets`).

4. **layout happens in the wrong place for listings.**  `Tabled.table`
   is `seq[RuledLine]`, *already laid out* (at `unbounded`, with the
   drawing), so a domain command lays out its own table:
   `activities/command.nim` threads `g.drawing[osOut]` down to
   `listActivities` (`:461`, `:641`).  the activity package should
   hand over a table, and `ui` lay it out.

5. **per-table facts are copied onto every line and kept in step by
   hand.**  `InTable` holds `width`, `frozen`, `heading`, `sorts`,
   `naming` and the subject of `thing` on each line.  `&`, `folded`
   and `headedBy` rewrite `heading` indices; `targets` widens `width`
   for a run of lines afterwards; `tableRuns` rediscovers which lines
   are one table by comparing `heading` and `width` (two tables
   without headings, of one width and touching, would merge).  `Laid`
   became a seq of records (step 0), but the records still carry the
   table rather than pointing to it.

6. **decoration mutates layout.**  fold marks (`withMark`), a plain
   header's extra space, `jump`/`sort`/`sorted` (`targets`) and
   `source` (`layout.fromSource`) are inserted into lines after or
   during layout, each with its own rule about padding (`trimmed`),
   and each able to change a width (`<jump …>` as markup), which is
   then patched (`targets`' last loop).  in a browser these would be
   styles on boxes, applied before layout, or overlays painted after.
   `headerPlace` depends on `withMark`'s layout silently (`name - 2`:
   the mark and its space).

7. **`window.nim` is two modules.**  1,311 lines: a layout model
   (`Laid`, `tableOf`, `&`, `folded`, `targets`, `placesOf`) and an
   interaction model (`View`, `stepped`, `moved`, `pushed`, `along`,
   …).  the second is good: pure functions of (state, move) → state,
   and `page` a pure view, which is the Elm architecture already.  the
   first is where findings 1, 3, 5 and 6 live.

8. **unmeasured cost.**  `drawnWidth` paints (as markup, serialises) a
   line to measure it, and `moved`/`widest`/`moving` measure every
   line on every key.  i have not measured this; it may be nothing.
   to judge: time `stepped` over a long summary, colour and markup.

## patterns that apply

* **browser: DOM → style → layout → paint.**  each stage consumes
  only the one before.  the program's stages exist, but layout reads
  paint (finding 1) and later stages re-parse earlier output (2, 3).
  `--no-style` in this model is a painter: a one-line change at the
  end.
* **measure vs paint** (text shaping, font metrics).  layout asks
  "how wide is this span here?"; the painter later draws stand-ins.
  plain's `*` and backticks are metrics, not a layout mode.
* **a document model, not markup.**  the summary has a `Piece` type
  already; its table is still markup inside.  a `Table` value
  (headings, rows of cells, each row's styles and group, each column's
  alignment, sort, naming) is the DOM.
* **a layout tree / display list.**  layout returns boxes with their
  columns: a table's column starts and widths, each line's cells
  (span ranges and columns), its row.  the window reads these; it
  never scans for `fill`.  decorations (cursor, jump, sort, fold mark)
  are styles applied to known boxes.
* **Elm architecture (Brick, Bubble Tea, ratatui's state/render
  split).**  already the shape of the interaction half of `window`:
  keep it.
* **Wadler/Hughes pretty-printers** (`group`, `fill`, `nest`) fit
  prose and help, less so tables; not worth a rewrite here, but `fill`
  is the same idea and could be a layout node rather than a style.

## the package model

nothing above needs a rule changed.  the types that matter know no
domain: a `Table` and its layout belong in `core/tabular` (or `ui`);
`Thing` stays a subject's name and an id, owned by `ui/window`;
sections (activity packages) already depend on the summary view and
build its `Piece`s; painters belong with `theme.Paint` in `core`.  the
one place the package model shapes the problem: the presentation point
(`summarySectionPoint`) carries `seq[Piece]`, and a `Piece`'s table is
markup because markup was the shared language low enough for everyone.
a typed `Table` in `core/tabular` is just as low.

## the independent review

a second reviewer (a subagent given the code and the question, not
this review's thesis) reached the same diagnosis: paint leaking into
layout, structure in styles parsed back, the window re-deriving
geometry, decorations spliced into content, per-table state on every
line, and `window.nim` mixing its concerns, with the interaction half
already Elm-shaped.  it added the `--no-window` point, the three
copies of the drawing, the four jobs of `fill`, `name - 2`, and most
of "noted for later" (each checked here before it was written down).
where it differs:

* it judged Wadler-style printers a poor fit (tables, a frozen
  column, a cursor); agreed.
* it put A *last*, after B's steps (geometry out of `ruledRows`, a
  structured table, overlays), so that the markup painter comes when
  there is little left to branch.  i put A first because it is small
  and fixes the reported problem now; either order works, and it is
  yours to choose.
* it pointed out what A costs that i did not: the readable
  `<th a | b>` form goes, and a table as markup becomes `<em
  distance><fill   >…`, longer and laid out.  if the content's form is
  still wanted (for writing sections, not themes), it can be a second
  output of its own, separate from the painter.

## options

**A. `--no-style` becomes a painter** (small).
`Drawing` splits in two: what layout measures (colour or plain: the
stand-ins' widths) and how the result is painted (colour, plain,
markup).  `Room` keeps only the first; `Paint` gets the second.  markup
is laid out exactly as colour is, and painted at the end by `markupOf`
of the laid-out line, so it shows `em` headings, `alt`, `fill`,
`select`, `cursor`, `jump` (not `th`/`tr`: those are the layout's
input, not looks).  the window's markup branches go
(`cursorRoom`/`placeOf`/`cellPlaces`/`targets`' special cases); the
cost: in the window a painted markup line is wider than its layout,
so it is painted after it is cut and then truncated to the screen
(a debugging view: acceptable?).  fixes finding 1 for markup and the
reported bug; leaves 2-6.

**B. a typed table, laid out once** (medium; after A).
`core/tabular` gets a `Table` value (headings, rows with styles and
group, columns with alignment) built by sections and listings in
place of `headingsLine`/`rowLine`; `cellsOf`, `blockOf`'s table
parsing, `withThings`/`withSorts` and `isNumber`'s guessing (as the
rule; kept, perhaps, as a default) go.  layout returns, beside the
lines, the columns' boxes and each line's row and cells; `InTable`
points to a per-table record instead of copying it.  `firstGap`,
`cellPlaces`, `headerPlace`'s `em` search and `resorted`'s text match
go; `targets` styles known cells.  `Tabled` holds a `Table`, so
`activities` stops laying out (finding 4).  fixes 2, 3, 4, 5, most of
6.  touches seven sections, the listings, and `window`'s layout half,
which is split off into its own module (7).

**C. a full layout tree and display list** (large).
B, plus layout returning a tree of boxes (text, table, section) and
the window painting a display list with overlays (cursor, marks),
re-laying out only on resize or a change of folds/order.  cleanest,
but most of its gain is already in B, and the window's text is
simple (lines of text and tables in sections).

**recommendation: A, then B**, each in its own small commits with
`main` working after each (as dev/sorting.md's steps were).  A is small
and answers the complaint; B removes the class of bug that
findings 2-6 are instances of.  C only if B shows it is needed.

## noted for later (outside this review)

* **a bug in `markupOf`** (`line.nim:219-236`): a table whose first
  heading is empty is written `<th><th  | ..all | ..12m | …>` (the
  efforts tables of `nch --no-style --no-window summary`).  it reads
  back as the same line, but it is not what anyone would write.
* `core/markup.nim:13`'s example `<em title><fill><hide 1/15>` is
  stale: no title has a `fill`.
* `line.stripped` calls `merged`, so every wrapped line goes through
  the selection's banding, which is meant for tables' gaps.
* `core/line.baseStyles` holds one view's vocabulary (`cursor`,
  `jump`, `sort`, `sorted`, `fold`, `source`): core knows the window's
  and the summary's styles by name.  (a theme must define them all, so
  they must be listed somewhere; whether core is the place is a
  question.)
* `calendar --shade` is refused without colour (`dwPlain`) but
  accepted as markup: decide which is meant.
* `numberColumns` returns `set[0 .. 31]`: a 33rd column is never
  aligned, silently (`tabular.nim:202`).
* `Choices.sorted` is keyed by "section/subject": two tables of one
  subject in one section would share an order.
* `calendar` changes its cell width by drawing (`cellWidth`: 3 or 5)
  and refuses `--shade` without colour: a view laying itself out by
  its painter, the same pattern as finding 1, smaller.
* `args/usage` builds `Room`s by hand (`Room(columns: …, drawing:
  room.drawing)`) in three places, as does `tabular.laidOut`: a
  `room.narrowed(columns)` would say it once.

## B or C, and the cursor (decided 2026-12-18: B)

**B** keeps layout's result a list of lines, each knowing what layout
knew: its table (one record: column starts and widths, frozen width,
things, sorts; lines point to it), its row, and its cells' spans and
columns.  folding and sorting lay the text out again, as now.

**C** makes layout's result a tree of boxes (text › section › table ›
row › cell, each with its extent), painted from a display list.
folding hides a node, sorting reorders rows without laying out again,
the cursor is a reference to a box, the headings and first column that
stay are properties of a table (CSS's `sticky`), and boxes can stand
side by side.  the cost: a real layout engine (sizes down, extents up)
and a display list, for a text that is only ever lines stacked
vertically: machinery ahead of its uses.  worth it only if boxes side
by side (a calendar beside a table), relayout's cost (unmeasured), or
deeper nesting become real.

**the way between, chosen**: B, with the laid-out text a tree only as
deep as the document is (a text of sections, each of lines and
tables, a table of rows): sections are nodes, not ranges of line
numbers; a row's identity is its thing (or its place); lines remain
the unit inside a block, and there is no 2-d layout.  `&`, `folded`'s
renumbering, `headedBy` and `tableRuns` go.

**the cursor is independent of B and C.**  two behaviours that
annoyed:

* **the goal column.**  the cursor is `(line, cell index)`, and ↓
  takes `min(column, places[target].high)` (`window.nim:1181`): on a
  header (one place) the index becomes 0 and the next table starts at
  its first cell; between two tables the index is kept, not the
  position.  editors keep where the cursor *wants* to be (vim's
  `curswant`): a goal, in text columns, set by ← → (and anything that
  chooses a cell), kept by ↑ ↓, which go to the place on the target
  line holding the goal, or the nearest.
* **a place wider than the window** (fixed in 0927af5c with the
  window's offset standing in for a position inside the place, and
  `-1`/`+2`/`+4` for brackets and marks in `along`, `whollyShown`,
  `followed`).  C would not avoid it: a box wider than the window
  needs the same rule.  the model both need: the cursor is a place,
  an offset inside it (only for a place wider than the window), and a
  goal column; the window follows one point (`place.first + offset`),
  and what must be in sight round a point (brackets, marks) is said in
  one function.
