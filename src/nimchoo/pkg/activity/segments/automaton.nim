## The pieces that many of a set of texts hold in common: the maximal common substrings.  Pure.
##
## A piece is *maximal at k* when at least `k` of the texts hold it and every piece one symbol longer (to either side) is
## held by fewer.  They are found with a suffix automaton of all the texts, each closed by a separator of its own, and the
## number of texts that hold each of its states: a state is a set of pieces that end in the same places, its longest the
## only one that may be maximal (the others are held wherever it is, so they extend to the left at no cost); extended to
## the right it is a move to another state, and to the left a state whose suffix link leads back to it.  Building the
## automaton and counting take time in proportion to the length of the texts (the counting in practice: each position
## climbs the suffix links until it meets a state its text has counted already).

import std/tables

{.push raises: [].}

type
  Symbol* = int32 ## a symbol of a text: 0 or more (the negatives are the separators)

  Common* = object ## a piece held by many texts
    text*, first*, len*: int ## where it is: `texts[text][first ..< first + len]`
    count*: int ## how many of the texts hold it

  Automaton = object
    len, link, endPos, count, mark: seq[int32]
    edges: seq[seq[(Symbol, int32)]] ## (symbol, state), for every state but the root
    rootEdges: Table[Symbol, int32] ## (the root has an edge for every symbol)

func newState(a: var Automaton, len, endPos: int32): int32 =
  a.len.add len
  a.link.add -1
  a.endPos.add endPos
  a.count.add 0
  a.mark.add -1
  a.edges.add @[]
  int32(a.len.high)

func edge(a: Automaton, v: int32, c: Symbol): int32 =
  ## The state `v` moves to on `c`; -1 for none.
  if v == 0:
    return a.rootEdges.getOrDefault(c, -1)
  for (s, t) in a.edges[v]:
    if s == c:
      return t
  -1

func setEdge(a: var Automaton, v: int32, c: Symbol, t: int32) =
  if v == 0:
    a.rootEdges[c] = t
    return
  for e in a.edges[v].mitems:
    if e[0] == c:
      e[1] = t
      return
  a.edges[v].add (c, t)

func extend(a: var Automaton, last: int32, c: Symbol, pos: int32): int32 =
  ## Add `c`, at `pos` of the joined texts, after the state of the whole text so far (`last`); the state of the whole
  ## text with it.
  let cur = a.newState(a.len[last] + 1, pos)
  var p = last
  while p != -1 and a.edge(p, c) == -1:
    a.setEdge(p, c, cur)
    p = a.link[p]
  if p == -1:
    a.link[cur] = 0
  else:
    let q = a.edge(p, c)
    if a.len[p] + 1 == a.len[q]:
      a.link[cur] = q
    else:
      let clone = a.newState(a.len[p] + 1, a.endPos[q])
      a.edges[clone] = a.edges[q] # (q is never the root: the root is no state's target)
      a.link[clone] = a.link[q]
      while p != -1 and a.edge(p, c) == q:
        a.setEdge(p, c, clone)
        p = a.link[p]
      a.link[q] = clone
      a.link[cur] = clone
  cur

func maximalCommon*(texts: openArray[seq[Symbol]], ks: openArray[int]): seq[Common] =
  ## The pieces maximal at any of `ks` (each 2 or more: a piece held by one text may hold a separator), each once, in no
  ## particular order.
  for k in ks:
    doAssert k >= 2, "a piece is common to 2 texts or more"
  var joined, textOf, startOf: seq[int32]
  for i, t in texts:
    startOf.add int32(joined.len)
    for c in t:
      doAssert c >= 0, "a symbol is 0 or more"
      joined.add c
      textOf.add int32(i)
    joined.add -1 - int32(i)
    textOf.add -1
  var a: Automaton
  discard a.newState(0, -1)
  var last = 0'i32
  var stateAt = newSeq[int32](joined.len)
    # (the state of the joined texts up to each position)
  for pos, c in joined:
    last = a.extend(last, c, int32(pos))
    stateAt[pos] = last
  for pos, t in textOf:
    if t >= 0:
      var v = stateAt[pos]
      while v > 0 and a.mark[v] != t:
        a.mark[v] = t
        inc a.count[v]
        v = a.link[v]
  var longerLeft = newSeq[int32](a.len.len)
    # (the most texts holding a piece one symbol longer to the left)
  for u in 1 ..< a.len.len:
    longerLeft[a.link[u]] = max(longerLeft[a.link[u]], a.count[u])
  for v in 1 ..< a.len.len:
    var longer = longerLeft[v]
    for (_, t) in a.edges[v]:
      longer = max(longer, a.count[t])
    var maximal = false
    for k in ks:
      if a.count[v] >= k and longer < k:
        maximal = true
    if maximal:
      let pos = int(a.endPos[v])
      let t = int(textOf[pos])
      doAssert t >= 0, "a piece held by two texts ends in a text, not at a separator"
      result.add Common(
        text: t,
        first: pos - int(a.len[v]) + 1 - startOf[t],
        len: int(a.len[v]),
        count: int(a.count[v]),
      )
