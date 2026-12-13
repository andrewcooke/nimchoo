import std/[sequtils, unittest]
import nimchoo/core/[line, markup]
import nimchoo/pkg/view/summary/blocks

suite "summary: a section's block":
  test "lines of text, whatever their styles, are lines; a line with no text, whatever its style, is blank":
    let ps =
      blockOf(@[~"<em ride> 1h", ~"from 10:24", ~"<hide aside>", ~"<em a> <hide b>"])
    check ps.allIt(it.kind == bkLine)
    check ps[0].line == ~"<em ride> 1h"
    check blockOf(@[plain(""), ~"<em >", ~"<tr >", ~"<hide >", newSeq[Span]()]).allIt(
      it.kind == bkBlank
    )
  test "th and tr side by side are one table, its lines as written; a th starts another":
    let lines = @[
      ~"<th climb | gain>",
      ~"<tr Farellones | <em +1211m>>",
      ~"<select <tr El Toyo | +245m>>",
      ~"<th x>",
      ~"<tr 1>",
    ]
    let ps = blockOf(lines)
    check ps.mapIt(it.kind) == @[bkTable, bkTable]
    check ps[0].lines == lines[0 .. 2] and ps[1].lines == lines[3 .. 4]
  test "a tr with no th above it is a table without headings; a line between ends a table":
    let ps = blockOf(@[~"<tr a | 1>", plain("note"), ~"<tr b | 2>"])
    check ps.mapIt(it.kind) == @[bkTable, bkLine, bkTable]
