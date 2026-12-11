## The heart-rate zones of a ride, as a section of the summary of an activity (`summary/sections`): the headline is the
## time with a heart rate, its average and its highest; then a table, a row a zone (the user's zones, `user/zones`): the
## zone and a bar as long as its share of the time (the longest the full width), in the theme's colour of the zone
## (`zone1` ... `zone6`, the sixth for any above it; the last zone, above the last edge, only if the ride was there), then the time, the share and its
## range in bpm.  Worked
## out when shown, from the heart rate as `ff` reads it for the impulse: the faults of the sensor ignored (`calc.cleaned`:
## an aside says how many), a gap longer than the default model's counting for nothing (`calc.inZones`).  Nothing for a ride with
## no heart rate, or a user with no FTHR.

import std/[math, options, strformat, strutils]
import ../../../core/[errors, extension, ids, line, markup]
import ../../library/ui/[interval, style]
import ../../spine/user/[profile, session, zones]
import ../../view/summary/[blocks, sections]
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
  ## The zone's range in bpm, `..115` for the first and `164..` for the last (`..`: a range).
  let edges = h.zones.edges
  let edge = proc(i: int): string =
    $int(round(edges[i] * float(h.fthr) / 100))
  if zone == 1:
    ".." & edge(0)
  elif zone == h.zones.count:
    edge(edges.high) & ".."
  else:
    edge(zone - 2) & ".." & edge(zone - 1)

func shown(z: InZones): seq[int] =
  ## The zones with a line: all but the last always, the last (above the last edge) if the ride was there.
  for zone in 1 ..< z.seconds.len:
    result.add zone
  if z.seconds[^1] > 0:
    result.add z.seconds.len

func headline(z: InZones, total: float): Line =
  let average = int(round(z.average))
  ~"<em zones> {interval(total)} with heart rate, average {average}bpm, highest {z.highest}bpm"

const headings = @["zone", "", "time", "share/%", "range/bpm"]

func barLines(z: InZones, h: Heart, total, longest: float): seq[Line] =
  result.add headingsLine(headings)
  for zone in z.shown:
    let s = z.seconds[zone - 1]
    let n = int(round(float(barWidth) * s / longest))
    let share = int(round(100 * s / total))
    let style = zoneStyle(zone)
    let range = rangeText(zone, h)
    let drawn = bar.repeat(n)
    result.add rowLine(
      @[
        ~"<{style} Z{zone}>",
        (if n > 0: ~"<{style} {drawn}>" else: @[]),
        plain(interval(s)),
        plain($share),
        ~"<hide {range}>",
      ]
    )

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Line] {.nimcall, raises: [StoreError].} =
  let h = heartOf(st.db, st.userId)
  if h.isNone:
    return @[]
  let heart = cleaned(readings(st.db, ActivityId(id)))
  let z = inZones(heart.kept, h.get, defaultModel().maxGapS)
  var total, longest = 0.0
  for s in z.seconds:
    total += s
    longest = max(longest, s)
  if total == 0:
    return @[]
  var aside: seq[Line]
  if heart.flat + heart.spikes > 0:
    aside.add faultsLine(heart.flat, heart.spikes).within(styleName"hide")
  let head = headline(z, total)
  @[head] & barLines(z, h.get, total, longest) & aside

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
