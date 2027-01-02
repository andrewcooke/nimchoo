## The heart-rate zones of a ride, as a section of the summary of an activity (`summary/sections`): the headline is
## the average and the highest heart rate, and how much of the active time has none, if that is long; then a table, a
## row a zone, the hardest at the top (the user's zones, `user/zones`): the zone and a bar as long as its share of the
## time (the longest the full width), shaded from the theme's scale `hrzone` (or its default scale), the first zone at
## 0 and the last at 1, evenly between (`line.shaded`: a background, so the bar is spaces, and without colour it is
## not seen); the last zone, above the last edge, only if the ride was there, then the time, the share and its range
## in bpm.  Each row is about where the ride was in the zone (`about.About`), which the window shows on the profile
## and the map. Worked out when shown, from the heart rate as `models` reads it for the impulse
## (`impulses.heartRuns`): while the ride was active, the faults of the sensor ignored (an aside says how many).
## Nothing for a ride with no heart rate, or a user with no FTHR.

import std/[algorithm, math, options, strutils]
import ../../../core/[errors, extension, ids, line, markup, tabular]
import ../../library/ui/[about, interval, quantity, style, units]
import ../../resource/db/statement
import ../../spine/importer/active
import ../../spine/user/[profile, session, zones]
import ../../view/summary/[blocks, sections]
import ./[calc, impulses]

{.push raises: [].}

const
  barWidth* = 30 ## the longest bar, in characters
  leastMissing = 60.0
    ## seconds: a shorter time with no heart rate is not said (the first reading of most rides is a little late)
  scale = "hrzone" ## the theme's scale the bars are shaded from
  dotScale = "inzone"
    ## and that of the pictures' dots (what was ridden in the zone), which are thinner

func rangeText(zone: int, h: Heart): Amount =
  ## The zone's range, written as a range is typed: `..115bpm` for the first, `164bpm..` for the last, `115..130bpm`
  ## (the unit once, after the last number).
  let limits = h.limits
  let edge = proc(i: int): Option[float] =
    some(float(limits[i]))
  if zone == 1:
    writtenRange(quHeartRate, none(float), edge(0))
  elif zone == h.zones.count:
    writtenRange(quHeartRate, edge(limits.high), none(float))
  else:
    writtenRange(quHeartRate, edge(zone - 2), edge(zone - 1))

func shown(z: InZones): seq[int] =
  ## The zones with a line: all but the last always, the last (above the last edge) if the ride was there.
  for zone in 1 ..< z.seconds.len:
    result.add zone
  if z.seconds[^1] > 0:
    result.add z.seconds.len

func headline(z: InZones, missing: float): Piece =
  ## The average and the highest, and if the ride was `missing` (seconds) of a heart rate for long, how long.
  headline(
    "zones",
    dotted(
      lineOf(written(quHeartRate, z.average)),
      greatest(written(quHeartRate, float(z.highest))),
    ),
    (if missing >= leastMissing: note(~"missing {interval(missing)}")
    else: @[]),
  )

const headings = @["zone", "", "time", "share", "range"]

func shade(z: InZones, zone: int): float =
  ## Where the zone is on a scale.
  float(zone - 1) / float(z.seconds.len - 1)

func ridden(z: InZones): seq[Option[About]] =
  ## What each row of the table is about: when the ride was in its zone (if it never was, no part of a picture is lit).
  for zone in z.shown.reversed:
    result.add some(
      About(
        kind: abBand,
        bands: z.stretches,
        band: zone,
        styles: shaded(dotScale, z.shade(zone)),
      )
    )

func bars(z: InZones, h: Heart, total, longest: float): Grid =
  ## The table of the zones, a row each, the hardest at the top.
  result = grid(headings)
  for zone in z.shown.reversed: # (the hardest at the top, as heart rates go up)
    let s = z.seconds[zone - 1]
    let n = int(round(float(barWidth) * s / longest))
    let share = share(100 * s / total)
    let range = rangeText(zone, h)
    result.rows.add row(
      @[
        ~"Z{zone}",
        (
          if n > 0: @[Span(text: " ".repeat(n), styles: shaded(scale, z.shade(zone)))]
          else: @[]
        ),
        lineOf(interval(s)),
        lineOf(share),
        ~"<hide {range}>",
      ]
    )

proc read(
    st: Session, ext: Extensions, id: int64
): seq[Piece] {.nimcall, raises: [StoreError].} =
  let h = heartOf(st.db, st.userId)
  if h.isNone:
    return @[]
  let heart = heartRuns(st.db, ActivityId(id))
  let z = inZones(heart.runs, h.get)
  var total, longest = 0.0
  for s in z.seconds:
    total += s
    longest = max(longest, s)
  if total == 0:
    return @[]
  let active = st.db.scalar(
    float, "select " & activeSql() & " from activity a where a.id = :id", id = id
  )
  result = @[
    headline(z, active - total), piece(bars(z, h.get, total, longest), about = z.ridden)
  ]
  if heart.flat + heart.spikes > 0:
    result.add piece(faultsLine(heart.flat, heart.spikes).within(styleName"hide"))

proc contribution*(): Contribution =
  ## The heart-rate zones of a ride, offered to the summary of the activities.
  contribute(
    summarySectionPoint,
    SummarySection(
      subject: "activities",
      name: "zones",
      tables: @["activity", "ride_break", "series", "user_zone", "user_profile"],
      summary: ~"the time the ride's heart rate spent in each of your zones",
      read: read,
    ),
  )
