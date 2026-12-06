## Climbs that are nearly the same: segments of which more than four fifths of each lies within 25 m of the other
## (`overlap.nearCopies`; the looser `isRepeat`, half of each, is for deciding whether a newly found climb is one that is
## stored already, and would join a whole road of nested climbs into one group).  A ride that stops a little short of a
## climb's finish makes a climb of its own (see work.nim), so these happen.  The report puts them in groups, the most
## ridden first, and offers to hide a climb only if it is a near copy of a more ridden one.  Retiring is by hand
## (`nch climbs --edit NAME --retire`).

import std/[algorithm, math, options, strformat, tables]
import ../../../core/ruled
import ../../library/ui/style
import ../../../core/markup
import ../../resource/db/statement
import ../../library/lookup/lookup
import ../../resource/db/store
import ../../../core/errors
import ../segments/[display, match, overlap, shown]
import ./[describe, report]

{.push raises: [].}

type
  Member* = object
    id*: int64
    name*: string ## as shown ("name₃")
    category*: Option[string]
    lengthM*, gainM*, gradient*: float
    efforts*: int
    unique*: int
      ## of the efforts, those of rides that did not match any of its near copies
    copies*: seq[int64]
      ## the ids of the climbs that are near copies of this one (directly)
    retired*: bool
    hideable*: bool
      ## it is a near copy of a climb that has more efforts, so it may be a duplicate of it

  Group* = object
    members*: seq[Member] ## the most ridden first

type DuplicateRow =
  tuple[
    id: int64,
    lengthM, gainM: float,
    retired: bool,
    efforts: int,
    category: Option[string],
    gradient: float,
  ]

proc duplicateGroups*(st: Store): seq[Group] {.raises: [StoreError].} =
  ## Groups of two or more segments that are near copies of each other (a segment that is a near copy of one of a group
  ## joins it), retired ones too.
  let names = shownNames(st)
  var members: seq[Member]
  var at = initTable[int64, int]() # the place in `members` of a climb
  for r in st.db.query(
    DuplicateRow,
    """select s.id, s.length_m, c.gain_m, s.retired,
         (select count(*) from effort e where e.segment_id = s.id), c.category, c.gradient_pct
         from segment s join climb c on c.segment_id = s.id order by s.id""",
  ):
    at[r.id] = members.len
    members.add Member(
      id: r.id,
      name: names.getOrDefault(r.id, unnamed),
      lengthM: r.lengthM,
      gainM: r.gainM,
      efforts: r.efforts,
      retired: r.retired,
      category: r.category,
      gradient: r.gradient,
    )
  # groups by union: a climb that overlaps one in a group is in it
  var parent = newSeq[int](members.len)
  for i in 0 ..< parent.len:
    parent[i] = i
  var hideable = newSeq[bool](members.len)
  var copies = newSeq[seq[int64]](members.len)
  proc root(i: int): int =
    var k = i
    while parent[k] != k:
      k = parent[k]
    k

  for (idI, idJ) in st.nearCopies:
    let i = at.must(idI)
    let j = at.must(idJ)
    copies[i].add idJ
    copies[j].add idI
    let a = root(i)
    let b = root(j)
    if a != b:
      parent[b] = a
    if members[j].efforts > members[i].efforts:
      hideable[i] = true
    if members[i].efforts > members[j].efforts:
      hideable[j] = true
  var byRoot = initOrderedTable[int, seq[Member]]()
  for i in 0 ..< members.len:
    members[i].hideable = hideable[i]
    members[i].copies = copies[i]
    byRoot.mgetOrPut(root(i), @[]).add members[i]
  for _, ms in byRoot:
    if ms.len < 2:
      continue
    var g = Group(members: ms)
    g.members.sort(
      proc(a, b: Member): int =
        result = cmp(b.efforts, a.efforts)
        if result == 0:
          result = cmp(a.id, b.id)
    )
    # the efforts that are this climb's alone: the ride has no effort on any climb that is a near copy of it
    for m in g.members.mitems:
      m.unique = st.db.scalar(
        int,
        "select count(*) from effort e where e.segment_id = :segmentId and not exists " &
          "(select 1 from effort x where x.activity_id = e.activity_id and " &
          "x.segment_id in (select value from json_each(:ids)))",
        segmentId = m.id,
        ids = jsonList(m.copies),
      )
    result.add g
  result.sort(
    proc(a, b: Group): int =
      var ea, eb = 0
      for m in a.members:
        ea += m.efforts
      for m in b.members:
        eb += m.efforts
      result = cmp(eb, ea)
  )

func duplicateLines*(groups: seq[Group], room: Room): seq[Line] =
  ## The groups, each a block of lines: the climbs with their length, gain and efforts (and how many of them are unique to
  ## the climb: none of its near copies was matched by that ride), the most ridden first; then, at
  ## the end, one line that shows how to hide a climb (NAME is any of those above that is a copy of one with more efforts).
  if groups.len == 0:
    return @[~"no climbs overlap: nothing to tidy"]
  result.add ~"climbs that are nearly the same (at least {int(round((1.0 - nearCopyLimit) * 100.0))}% of each is within {int(gateRadius)}m of the other), the most ridden first:"
  var anyToHide = false
  for g in groups:
    result.add ~""
    var cells: seq[seq[string]]
    for m in g.members:
      cells.add climbCells(
        ClimbInfo(
          name: cut(m.name),
          category: m.category,
          lengthM: m.lengthM,
          gainM: m.gainM,
          gradient: m.gradient,
        )
      ) & @[fmt"{m.unique}/{m.efforts}", (if m.retired: "retired" else: "")]
    result.add ruled(
      climbHeadings & @["unique / efforts", ""],
      cells,
      room,
      indent = 2,
      right = {2, 3, 4, 5},
    )
    for m in g.members:
      if m.hideable and not m.retired:
        anyToHide = true
  if anyToHide:
    result.add ~""
    result.add ~"hide: `nch climbs --edit 'NAME' --retire`"
      # (NAME: any climb above that is a copy of one with more efforts)
