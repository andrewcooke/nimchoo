## A canvas of dots drawn as braille: each character a cell of 2 dots across and 4 down (U+2800 to U+28FF), so a line
## drawn in it is finer than the characters, and light (`altitude`'s profile of a ride).  A cell with no dot is a space,
## so that the text copies and wraps as text.  Pure.

import std/[options, sequtils, unicode]

{.push raises: [].}

const
  cellDots* = (across: 2, down: 4) ## the dots of a character
  blank = 0x2800 ## the braille character with no dot
  bits = [[0x01, 0x02, 0x04, 0x40], [0x08, 0x10, 0x20, 0x80]]
    ## the bit of each dot of a cell, by its column, then its row from the top

type Braille* = object
  ## the dots, `width` across and `height` down, the first at the top left
  width*, height*: int
  cells: seq[seq[int]] ## the bits of each cell, by row of cells, then column

func braille*(width, height: int): Braille =
  ## A canvas with no dot, `width` dots across and `height` down (rounded up to whole cells).
  doAssert width >= 0 and height >= 0
  result.width = width
  result.height = height
  let rows = (height + cellDots.down - 1) div cellDots.down
  let columns = (width + cellDots.across - 1) div cellDots.across
  result.cells = newSeqWith(rows, newSeq[int](columns))

func columns*(b: Braille): int =
  ## How many characters across.
  (b.width + cellDots.across - 1) div cellDots.across

func rows*(b: Braille): int =
  ## How many characters down.
  b.cells.len

func dot*(b: var Braille, x, y: int) =
  ## The dot `x` across and `y` down, from 0 at the top left; one outside the canvas is not drawn.
  if x < 0 or y < 0 or x >= b.width or y >= b.height:
    return
  b.cells[y div cellDots.down][x div cellDots.across] =
    b.cells[y div cellDots.down][x div cellDots.across] or
    bits[x mod cellDots.across][y mod cellDots.down]

func isEmpty*(b: Braille, row, column: int): bool =
  ## Whether the cell has no dot.
  b.cells[row][column] == 0

func cell*(b: Braille, row, column: int): string =
  ## The character of a cell: its dots in braille, a space if it has none.
  let c = b.cells[row][column]
  if c == 0:
    " "
  else:
    Rune(blank + c).toUTF8

func text*(b: Braille): seq[string] =
  ## Each row of cells as text.
  for row in 0 ..< b.rows:
    var s = ""
    for column in 0 ..< b.columns:
      s.add b.cell(row, column)
    result.add s

func lineThrough*(levels: openArray[Option[int]], width, rows, top: int): Braille =
  ## A line of dots through a level for each dot across (none: a gap), joined from each to the next however steep, on a
  ## canvas `rows` characters high; `top` the level of its highest dot.
  result = braille(width, rows * cellDots.down)
  var prev = none(int)
  for x, level in levels:
    if level.isNone:
      prev = none(int)
      continue
    let y = level.get
    let p = prev.get(y)
    for dy in min(p + 1, y) .. max(p - 1, y): # (from beside the last dot to this one)
      result.dot(x, top - dy)
    prev = some(y)
