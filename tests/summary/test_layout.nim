import std/[options, sequtils, unittest]
import nimchoo/core/line
import nimchoo/packages/summary/[layout, sections]

func lines(prefix: string, n: int): seq[Line] =
  for k in 1 .. n:
    result.add plain(prefix & $k)

func shown(name: string, heights: array[3, int]): Shown =
  ## A section whose form at each level has that many lines ("name.level.k"; 0: no form there).
  result.name = name
  for level in 0 ..< 3:
    if heights[level] > 0:
      result.forms[level] = some(lines(name & "." & $(level + 1) & ".", heights[level]))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

let title = plain("title")

suite "summary: fitting the window":
  test "with room, every section at its highest level, in order":
    let p = page(title, @[shown("a", [1, 2, 3]), shown("b", [1, 0, 2])], 80, 20)
    check p.texts == @["title", "a.3.1", "a.3.2", "a.3.3", "b.3.1", "b.3.2"]
  test "the levels rise in the sections' order until the next form does not fit; those left out are named":
    # room 5 below the title: a1 b1 c1 (3), a2 (+1: 4), b2 would be 5 lines and fits ...
    let ss = @[shown("a", [1, 2, 4]), shown("b", [1, 2, 0]), shown("c", [1, 3, 0])]
    check page(title, ss, 80, 6).texts ==
      @["title", "a.2.1", "a.2.2", "b.2.1", "b.2.2", "c.1.1"]
    # ... and with one line less, b stays at level 1: the next form, c's at level 2, is not tried
    check page(title, ss, 80, 5).texts == @["title", "a.2.1", "a.2.2", "b.1.1", "c.1.1"]
  test "a section left out is named on the last line, and room is kept for it":
    let ss = @[shown("a", [2, 0, 0]), shown("b", [1, 0, 0]), shown("c", [1, 0, 0])]
    let p = page(title, ss, 80, 4)
    check p.texts == @["title", "a.1.1", "a.1.2", "... b, c"]
    check $p[^1][0].styles[0] == "bad"
  test "a section with nothing at level 1 comes in at level 2":
    let ss = @[shown("a", [1, 1, 0]), shown("b", [0, 1, 0])]
    check page(title, ss, 80, 10).texts == @["title", "a.2.1", "b.2.1"]
  test "every line is cut to the width":
    let long = Shown(
      name: "x", forms: [some(@[plain("0123456789")]), none(seq[Line]), none(seq[Line])]
    )
    check page(plain("a long title"), @[long], 6, 10).texts == @["a lon…", "01234…"]
  test "full: every section at its highest level, nothing cut":
    check full(title, @[shown("a", [1, 2, 0]), shown("b", [0, 0, 1])]).texts ==
      @["title", "a.2.1", "a.2.2", "b.3.1"]
