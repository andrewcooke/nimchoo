## The window's keys, as `?` shows them: a table of those that do something where the window is (`Help`), in a box over
## the page (`helped`), which stays in sight round it.  Any key closes the box (`helpMoved`); in a window too low for
## all of it, the keys that move up and down scroll it first.  Pure.

import std/[options, sequtils]
import ../../../core/[line, markup, tabular]
import ./[bindings, laidout, overlay]

{.push raises: [].}

type Help* = object ## what the window shows, which says what its keys do
  here*: set[Here]
  own*: seq[tuple[key: char, does: string]]
    ## the keys of the text's own (the summary's: `m`, a small map of the thing)

func helpTable*(h: Help): Grid =
  ## The keys and what each does, in groups with a blank row between.
  var listed: seq[tuple[part: Part, keys, does: string]]
  for part in Part:
    for b in windowKeys:
      if b.part == part and b.isIn(h.here):
        if listed.len > 0 and listed[^1].keys == b.keys: # (one key, for several things)
          listed[^1].does.add ", " & b.does
        else:
          listed.add (part, b.keys, b.does)
    if part == ptOwn:
      for o in h.own:
        listed.add (part, $o.key, o.does)
  func group(p: Part): int =
    ## Those of the pages, the text's own and the rest are one.
    min(ord(p), ord(ptPages))

  var rows: seq[Row]
  for k, l in listed:
    if k > 0 and l.part.group != listed[k - 1].part.group:
      rows.add row(@[plain(""), plain("")])
    rows.add row(@[~"<code {l.keys}>", plain(l.does)])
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
  page.boxed(
    (~"<em keys>{arrows}").asDrawn(room.drawing), keys[first ..< first + rows], room
  )
