import std/unittest
import nimchoo/pkg/library/ui/braille

suite "braille: a canvas of dots":
  test "a cell is 2 dots across and 4 down, each dot its own bit of the character":
    var b = braille(2, 4)
    check b.text == @[" "] # (no dot: a space)
    b.dot(0, 0)
    check b.text == @["⠁"]
    b.dot(1, 3)
    check b.text == @["⢁"]
    for y in 0 .. 3:
      b.dot(0, y)
      b.dot(1, y)
    check b.text == @["⣿"]

  test "the size is rounded up to whole cells, and a dot outside is not drawn":
    var b = braille(3, 5)
    check (b.columns, b.rows) == (2, 2)
    b.dot(2, 4)
    b.dot(3, 0)
    b.dot(-1, 0)
    check b.text ==
      @["  ", " ⠁"] # (only the dot inside: the third across, the fifth down)
    check b.isEmpty(0, 0) and not b.isEmpty(1, 1)
