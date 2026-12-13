## Things joined in pairs, as groups: two things are in one group when a chain of pairs links them (a joins b, b joins c:
## a, b and c are one group).  Pure.

import std/tables

{.push raises: [].}

func groupsOf*[T](things: seq[T], pairs: seq[tuple[a, b: T]]): seq[seq[T]] =
  ## The things in groups, a group for each set linked by `pairs` (a pair with a thing not in `things` links nothing); the
  ## groups in the order of their first thing, each in the order of `things`.
  var parent = initTable[T, T]() # a thing's group, named by one of its things
  for t in things:
    parent[t] = t
  func root(parent: Table[T, T], t: T): T =
    result = t
    while parent.getOrDefault(result, result) != result:
      result = parent.getOrDefault(result, result)

  for (a, b) in pairs:
    if a in parent and b in parent:
      let (ra, rb) = (parent.root(a), parent.root(b))
      if ra != rb:
        parent[rb] = ra
  var order: seq[T] # the groups, by their first thing
  var members = initTable[T, seq[T]]()
  for t in things:
    let r = parent.root(t)
    if r notin members:
      order.add r
    members.mgetOrPut(r, @[]).add t
  for r in order:
    result.add members.getOrDefault(r)

func groupNumbers*[T](things: seq[T], groups: seq[seq[T]]): seq[int] =
  ## The number of each thing's group (its place in `groups`, where every thing is), in the order of `things`: for a table
  ## that shades each group as one (a row in the group of the row above is in `same`: `tabular.ruledRows`).
  var number = initTable[T, int]()
  for k, g in groups:
    for t in g:
      number[t] = k
  for t in things:
    doAssert t in number, "every thing in a group"
    result.add number.getOrDefault(t)
