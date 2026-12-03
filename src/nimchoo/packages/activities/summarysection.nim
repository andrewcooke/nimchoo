## The ride, as a section of the summary of an activity (`summary/sections`): its times and speed (level 1), then when it
## began and ended and its tags (level 2).  The title of the page already says the distance and the active time.

import std/[options, strformat, strutils, times]
import ../../core/[errors, extension, line]
import ../../core/markup
import ../db/statement
import ../fit/time
import ../importer/[active, describe]
import ../summary/sections
import ../ui/interval
import ../user/session

{.push raises: [].}

type Ride = object ## what the section shows of an activity
  startT, endT: int64 ## Unix seconds
  distanceM: Option[float]
  activeS: float
  tags: seq[string] ## in the order of their folded forms

func speedText(r: Ride): string =
  ## "21.8km/h": the distance over the active time; "-" if either is missing.
  if r.distanceM.isNone or r.activeS <= 0:
    return "-"
  let kmh = r.distanceM.get / r.activeS * 3.6
  fmt"{kmh:.1f}km/h"

proc forms(r: Ride, zone: Timezone): Forms =
  let first = ~"<em ride> {interval(r.activeS)} active of {interval(float(r.endT - r.startT))}, {speedText(r)}"
  let clock = proc(t: int64): string =
    dateTimeText(UnixTime(t), zone)[11 .. 15]
  var tags: Line
  for k, t in r.tags:
    if k > 0:
      tags.add span(" ")
    tags.add ~"<tag {t}>"
  result[0] = some(@[first])
  var more = @[first, ~"     from {clock(r.startT)} to {clock(r.endT)}"]
  if tags.len > 0:
    more.add plain("     ") & tags
  result[1] = some(more)

proc read(st: Session, id: int64): Option[Drawn] {.nimcall, raises: [StoreError].} =
  let got = st.db.queryOne(
    tuple[startT, endT: int64, distanceM: Option[float], activeS: float, tags: string],
    "select a.start_epoch, a.end_epoch, a.distance_m, " & activeSql() &
      """, coalesce((select group_concat(tag, ' ') from (select tag from activity_tag
            where activity_id = a.id order by folded)), '')
        from activity a where a.id = :id""",
    id = id,
  )
  if got.isNone:
    return none(Drawn)
  let r = got.get
  let ride = Ride(
    startT: r.startT,
    endT: r.endT,
    distanceM: r.distanceM,
    activeS: r.activeS,
    tags: r.tags.splitWhitespace,
  )
  let zone = local()
  some(
    proc(width: int): Forms =
      forms(ride, zone)
  )

proc contribution*(): Contribution =
  ## The ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "ride",
      summary: "the times and speed of the ride, when it began and ended, its tags",
      read: read,
    ),
  )
