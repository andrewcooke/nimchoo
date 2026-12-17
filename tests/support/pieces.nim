## In tests, a section's block (`summary/blocks.Piece`) as the lines it was read from: each line of text, a blank line,
## each line of a table.

import nimchoo/core/line
import nimchoo/pkg/view/summary/blocks

{.push raises: [].}

func linesIn*(pieces: seq[Piece]): seq[Line] =
  for p in pieces:
    case p.kind
    of bkLine:
      result.add p.line
    of bkBlank:
      result.add newSeq[Span]()
    of bkTable:
      result.add p.lines
