## The pieces many texts hold in common (segments/automaton.nim), against a count of every piece of small texts.

import std/[random, sets, tables, unittest]
import nimchoo/pkg/activity/segments/automaton

func pieceOf(texts: seq[seq[Symbol]], c: Common): seq[Symbol] =
  texts[c.text][c.first ..< c.first + c.len]

func holders(texts: seq[seq[Symbol]]): Table[seq[Symbol], int] =
  ## Every piece of the texts, and how many texts hold it.
  for t in texts:
    var mine: HashSet[seq[Symbol]]
    for i in 0 ..< t.len:
      for j in i + 1 .. t.len:
        mine.incl t[i ..< j]
    for p in mine:
      result.mgetOrPut(p, 0) += 1

func maximalByCount(texts: seq[seq[Symbol]], ks: seq[int]): HashSet[seq[Symbol]] =
  ## The maximal pieces, by trying every symbol to either side of every piece.
  let held = holders(texts)
  var symbols: HashSet[Symbol]
  for t in texts:
    for c in t:
      symbols.incl c
  for p, n in held:
    var longer = 0
    for c in symbols:
      longer = max(longer, held.getOrDefault(@[c] & p))
      longer = max(longer, held.getOrDefault(p & @[c]))
    for k in ks:
      if n >= k and longer < k:
        result.incl p

suite "segments: the pieces many texts hold":
  test "a piece three texts hold, and nothing longer, is maximal at 3":
    let texts = @[@[9'i32, 1, 2, 3, 8], @[7'i32, 1, 2, 3], @[1'i32, 2, 3, 6]]
    let found = maximalCommon(texts, [3])
    check found.len == 1
    check pieceOf(texts, found[0]) == @[1'i32, 2, 3]
    check found[0].count == 3

  test "a piece held by fewer than the limit is not found":
    check maximalCommon(@[@[1'i32, 2], @[1'i32, 2]], [3]).len == 0

  test "a text holding a piece twice counts once":
    check maximalCommon(@[@[1'i32, 2, 1, 2], @[1'i32, 2]], [2]).len == 1
    check maximalCommon(@[@[1'i32, 2, 1, 2], @[3'i32]], [2]).len == 0

  test "a piece maximal at two limits is found once":
    let texts = @[@[1'i32, 2], @[1'i32, 2], @[1'i32, 2], @[1'i32, 2]]
    check maximalCommon(texts, [3, 2]).len == 1

  test "the pieces are those of a count of every piece, for random texts":
    var r = initRand(7)
    for round in 1 .. 200:
      var texts: seq[seq[Symbol]]
      for i in 0 ..< r.rand(1 .. 7):
        var t: seq[Symbol]
        for j in 0 ..< r.rand(0 .. 12):
          t.add Symbol(r.rand(0 .. 3))
        texts.add t
      let ks = @[r.rand(2 .. 4), 2]
      var found: HashSet[seq[Symbol]]
      for c in maximalCommon(texts, ks):
        check c.count == holders(texts)[pieceOf(texts, c)]
        check not found.containsOrIncl(pieceOf(texts, c))
      check found == maximalByCount(texts, ks)

  test "a limit under 2 is a bug":
    expect AssertionDefect:
      discard maximalCommon(@[@[1'i32]], [1])
