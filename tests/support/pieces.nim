## In tests, a section's block (`summary/blocks.Piece`) as it is printed: each line of text, a blank line, each line of
## a table laid out (at its natural width, in colour).

import nimchoo/core/[line, tabular]
import nimchoo/pkg/view/summary/blocks

{.push raises: [].}

func linesIn*(pieces: seq[Piece]): seq[Line] =
  for p in pieces:
    case p.kind
    of bkHeadline:
      result.add p.lineOf
    of bkLine:
      result.add p.line
    of bkBlank:
      result.add newSeq[Span]()
    of bkTable:
      result.add ruled(p.grid, room(unbounded))
