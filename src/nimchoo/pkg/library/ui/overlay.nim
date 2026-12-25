## A box drawn over a page of the window, in the middle of it, the page in sight round it: the keys (`keyhelp`), a small
## map (`inset`).  Pure.

import std/[sequtils, strutils]
import ../../../core/line
import ./laidout

{.push raises: [].}

const
  padding = 2 ## the box's border and the space inside it, each side
  borders* = 2 ## the box's lines above and below what it holds

func boxed*(
    page: seq[Drawn], heading: Drawn, lines: seq[Drawn], room: Room
): seq[Drawn] =
  ## The page with the lines in a box as wide as they are (or as the window allows), the heading in its top edge, over all
  ## but its last line (the status line).
  let most = max(1, room.columns - 2 * padding)
  let heading = heading.truncated(most)
  let inside =
    clamp(max(lines.mapIt(it.width).foldl(max(a, b), 0), heading.width), 1, most)
  func ruled(text: string): Drawn =
    Drawn(@[Span(text: text, styles: @[styleName(lineStyle)])])

  var box = @[
    ruled("┌ ") & heading &
      ruled(" " & "─".repeat(max(0, inside - heading.width)) & "┐")
  ]
  for l in lines:
    box.add ruled("│ ") & l.truncated(inside).padded(inside) & ruled(" │")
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
