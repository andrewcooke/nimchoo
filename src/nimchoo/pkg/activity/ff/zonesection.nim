## The heart-rate zones of a ride, as a section of the summary of an activity (`summary/sections`): the headline is the
## time with a heart rate, its average and its highest; then a line a zone (the user's zones, `user/zones`): a bar as
## long as its share of the time (the longest the full width), then the time, the share and its range in bpm (plain
## lines, not a table: the bars line up, the figures follow them), in the theme's colour of the zone (`zone1` ... `zone6`; the sixth, above the last edge, only if the ride was there).  Worked
## out when shown, from the heart rate as `ff` reads it for the impulse: readings above the ceiling ignored (an aside
## says how many), a gap longer than the default model's counting for nothing (`calc.inZones`).  Nothing for a ride with
## no heart rate, or a user with no FTHR.  Two forms: the bars, and one line of the times for a narrow window.

import std/[math, options, strformat, strutils]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/[interval, style]
import ../../spine/user/[profile, session, zones]
import ../../view/summary/sections
import ./[calc, impulses]

{.push raises: [].}

const
  barWidth* = 30 ## the longest bar, in characters
  bar = "█"

func zoneStyle(zone: int): StyleName =
  case zone
  of 1:
    styleName"zone1"
  of 2:
    styleName"zone2"
  of 3:
    styleName"zone3"
  of 4:
    styleName"zone4"
  of 5:
    styleName"zone5"
  else:
    styleName"zone6"

func rangeText(zone: int, h: Heart): string =
  ## The zone's range in bpm, `..115` for the first and `164..` for the sixth (`..`: a range).
  let edge = proc(i: int): string =
    $int(round(h.zones[i] * float(h.fthr) / 100))
  if zone == 1:
    ".." & edge(0)
  elif zone == 6:
    edge(4) & ".."
  else:
    edge(zone - 2) & ".." & edge(zone - 1)

func shown(z: InZones): seq[int] =
  ## The zones with a line: 1 to 5 always, 6 if the ride was there.
  result = @[1, 2, 3, 4, 5]
  if z.seconds[6] > 0:
    result.add 6

func headline(z: InZones, total: float): Line =
  let average = int(round(z.average))
  ~"<em zones> {interval(total)} with heart rate, average {average}bpm, highest {z.highest}bpm"

func barLines(z: InZones, h: Heart, total, longest: float): seq[Line] =
  for zone in z.shown:
    let s = z.seconds[zone]
    let n = int(round(float(barWidth) * s / longest))
    let share = int(round(100 * s / total))
    let style = zoneStyle(zone)
    let range = rangeText(zone, h)
    let drawn = (if n > 0: " " & bar.repeat(n) else: "")
    result.add ~"<{style} Z{zone}{drawn}> {interval(s)} {share}% <hide {range}bpm>"

func compactLine(z: InZones): Line =
  for zone in z.shown:
    if result.len > 0:
      result.add ~" · "
    let style = zoneStyle(zone)
    result.add ~"<{style} Z{zone}> {interval(z.seconds[zone])}"

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Form] {.nimcall, raises: [StoreError].} =
  let h = heartOf(st.db, st.userId)
  if h.isNone:
    return @[]
  let (kept, dropped) = withinCeiling(readings(st.db, ActivityId(id)), h.get.fthr)
  let z = inZones(kept, h.get, defaultModel().maxGapS)
  var total, longest = 0.0
  for s in z.seconds:
    total += s
    longest = max(longest, s)
  if total == 0:
    return @[]
  var aside: seq[Line]
  if dropped > 0:
    let top = int(ceilingPct * float(h.get.fthr) / 100)
    aside.add ~"<hide {dropped} readings above {top}bpm ignored: a fault of the sensor?>"
  let head = headline(z, total)
  @[
    @[head] & barLines(z, h.get, total, longest) & aside,
    @[head, compactLine(z)] & aside,
  ]

proc contribution*(): Contribution =
  ## The heart-rate zones of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "zones",
      summary: "the time the ride's heart rate spent in each of your zones",
      read: read,
    ),
  )
