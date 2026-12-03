## The climbs of a ride, as a section of the summary of an activity (`summary/sections`): every climb the ride went up, the
## selected climbs first and in the selection's colour (dev/summary.md, F 11), then the others, the biggest first; each the
## standard way (`describe`), with the ride's time on it and where that time ranks among the user's own attempts.  Level
## 1: how many, and the first; level 2: a table; level 3: the table with the user's best time (the rank says how many).

import std/[algorithm, options, sequtils, sets, times]
import ../../core/[errors, extension, ids, line, ruled]
import ../../core/markup
import ../db/store
import ../fit/time
import ../importer/describe
import ../summary/sections
import ../ui/vocabulary
import ../user/session
import ./[attempts, chosen, describe, report]

{.push raises: [].}

type ClimbOnRide = object ## a climb of the ride, and how the ride did on it
  climb: ClimbInfo
  selected: bool
  elapsed: float ## the ride's fastest pass, seconds
  rank, total: int ## its rank among the user's own attempts
  best: float ## the user's fastest, seconds
  bestStart: int64 ## when the ride of the fastest began (Unix seconds)

proc rowOf(c: ClimbOnRide, full: bool, zone: Timezone): seq[Line] =
  result = climbCells(c.climb).mapIt(plain(it))
  result.add plain(duration(c.elapsed))
  result.add plain($c.rank & " of " & $c.total)
  if full:
    result.add plain(duration(c.best) & " " & dateText(UnixTime(c.bestStart), zone))

proc forms(cs: seq[ClimbOnRide], width: int, zone: Timezone): Forms =
  let first = cs[0]
  let more = (if cs.len > 1: ~", and {cs.len - 1} more" else: plain(""))
  result[0] = some(
    @[
      ~"<em climbs> {cs.len}: {first.climb.name} {gainText(first.climb.gainM)} in {duration(first.elapsed)} ({first.rank} of {first.total})" &
        more
    ]
  )
  let styles = cs.mapIt(
    if it.selected:
      @[selectedStyle]
    else:
      @[]
  )
  for (level, full) in [(1, false), (2, true)]:
    var header = @["climb", "cat", "length", "gain", "gradient", "time", "rank"]
    if full:
      header.add "best"
    result[level] = some(
      ruled(
        header,
        cs.mapIt(rowOf(it, full, zone)),
        room(width),
        right = {1, 2, 3, 4, 5, 6},
        rowStyles = styles,
        alternate = false,
      )
    )

proc read(st: Session, id: int64): Option[Drawn] {.nimcall, raises: [StoreError].} =
  let ids = climbsOfActivities(st, @[ActivityId(id)])
  if ids.len == 0:
    return none(Drawn)
  let picked = chosenClimbs(st).toHashSet
  var cs: seq[ClimbOnRide]
  for k, s in summaries(st, ids): # (in the order of `ids`)
    let mine = s.attempts.filterIt(int64(it.activityId) == id)
    if mine.len == 0:
      continue
    let pass = mine[mine.mapIt(it.elapsed).minIndex]
    let best = s.attempts[s.attempts.mapIt(it.elapsed).minIndex]
    cs.add ClimbOnRide(
      climb: s.climb,
      selected: ids[k] in picked,
      elapsed: pass.elapsed,
      rank: pass.rank,
      total: pass.total,
      best: best.elapsed,
      bestStart: int64(best.activity.startT),
    )
  if cs.len == 0:
    return none(Drawn)
  cs.sort(
    proc(a, b: ClimbOnRide): int =
      cmp(b.selected, a.selected)
  ) # (stable: the biggest first within each)
  let zone = local()
  some(
    proc(width: int): Forms =
      forms(cs, width, zone)
  )

proc contribution*(): Contribution =
  ## The climbs of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "climbs",
      summary:
        "the climbs of the ride (the selected ones first), its time on each and how it ranks among yours",
      read: read,
    ),
  )
