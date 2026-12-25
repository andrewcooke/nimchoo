## The window's keys, as `?` shows them: a table of those that do something where the window is (`Help`), in a box over the
## page (`helped`), which stays in sight round it.  Any key closes the box (`helpMoved`); in a window too low for all of
## it, the keys that move up and down scroll it first.  Pure.

import std/[options, sequtils, strutils]
import ../../../core/[line, markup, tabular]
import ./laidout

{.push raises: [].}

type Help* = object ## what the window shows, which says what its keys do
  paging*: bool ## one text of several (the summary's things)
  folding*: bool ## a text in sections
  opening*: bool ## names to open
  sorting*: bool ## headings to sort a table by
  back*: bool ## opened from another text
  searching*: bool ## with a search
  overview*: bool ## with a picture that is moved from its overview
  own*: seq[tuple[key: char, does: string]]
    ## the keys of the text's own (the summary's: `M`, a map of the thing)

const
  padding = 2 ## the box's border and the space inside it, each side
  borders = 2 ## the box's lines above and below the keys

func helpTable(h: Help): Grid =
  ## The keys and what each does, in groups with a blank row between.
  var rows: seq[Row]
  proc add(keys, does: string) =
    rows.add row(@[~"<code {keys}>", plain(does)])

  proc gap() =
    rows.add row(@[plain(""), plain("")])

  add "↑ ↓ ← →", "move the cursor"
  if h.overview:
    add "← →", "on the sparkline: the profile left, right"
  add "k j", "the page up, down a line"
  add "h l", (if h.folding: "the section left, right" else: "the page left, right")
  add "space PgDn",
    "a page down" & (if h.paging: "; space at the end: the next one" else: "")
  add "b PgUp", "a page up"
  add "Home End, g G", "the top, the end"
  gap()
  if h.folding:
    add "Tab Shift-Tab", "the next section, the previous"
    add "- =", "this section: less, more"
    add "_ +", "every section: less, more"
  let enter =
    (if h.opening: @["open a name"] else: @[]) &
    (if h.sorting: @["sort by a heading"] else: @[]) &
    (if h.folding: @["fold a section"] else: @[])
  if enter.len > 0:
    add "Enter", enter.join(", ")
    gap()
  if h.paging:
    add (if h.searching: "Shift ← →" else: "n p, Shift ← →"),
      "the next one, the previous"
    add "Shift Home End", "the first one, the last"
  for o in h.own:
    add $o.key, o.does
  if h.searching:
    add "n p", "the next match, the previous"
    add "/", "search for another text"
    add "Esc", "end the search"
  else:
    add "/", "search, then n p for the matches"
    if h.back:
      add "Esc ⌫", "back"
  add (if h.back or h.searching: "q" else: "q Esc"), "quit"
  grid(rows)

func helpLines*(h: Help, room: Room): seq[Drawn] =
  ## The keys, a line each, as drawn.
  ruledRows(h.helpTable, room.boundless, alternate = false).lines.mapIt(
    it.line.asDrawn(room.drawing)
  )

func shownRows(lines: int, room: Room): int =
  ## How many of the keys' lines the box shows (one at least): the window's, but for its borders and the status line.
  clamp(room.textRows - borders, 1, max(1, lines))

func helpMoved*(top: int, m: int, h: Help, room: Room): Option[int] =
  ## The first line of the keys shown after a key that moves `m` lines (0: one that does not move up or down); none:
  ## the box is closed, by any other key, and by any at all if it shows every line.
  let n = h.helpLines(room).len
  let most = n - shownRows(n, room)
  if m != 0 and most > 0:
    some(clamp(top + m, 0, most))
  else:
    none(int)

func helped*(page: seq[Drawn], h: Help, top: int, room: Room): seq[Drawn] =
  ## The page with the box of keys in the middle of it, over all but its last line (the status line), from the line
  ## `top` of the keys; what goes on above or below is said in its title.
  let keys = h.helpLines(room)
  let rows = shownRows(keys.len, room)
  let first = clamp(top, 0, keys.len - rows)
  let arrows =
    (if first > 0: " ↑" else: "") & (if first + rows < keys.len: " ↓" else: "")
  let title = (~"<em keys>{arrows}").asDrawn(room.drawing)
  let inside = max(
    1,
    min(
      room.columns - 2 * padding,
      max(keys.mapIt(it.width).foldl(max(a, b)), title.width),
    ),
  )
  func ruled(text: string): Drawn =
    Drawn(@[Span(text: text, styles: @[styleName(lineStyle)])])

  var box = @[
    ruled("┌ ") & title &
      ruled(" " & "─".repeat(max(0, inside - title.width)) & "┐")
  ]
  for k in keys[first ..< first + rows]:
    box.add ruled("│ ") & k.truncated(inside).padded(inside) & ruled(" │")
  box.add ruled("└" & "─".repeat(inside + 2) & "┘")
  let width = inside + 2 * padding
  let left = max(0, (room.columns - width) div 2)
  let above = max(0, (room.textRows - box.len) div 2)
  result = page
  for n, l in box:
    let k = above + n
    if k < min(room.textRows, page.len):
      let before = page[k].sliced(0, left).padded(left)
      let after = page[k].sliced(left + width, room.columns)
      let beyond = max(0, page[k].width - left - width)
      result[k] =
        before & l & Drawn(newSeq[Span]()).padded(beyond - after.width) & after
        # (a wide character cut at the box's right edge leaves a column to fill)
