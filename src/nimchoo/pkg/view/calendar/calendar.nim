## Marks on a calendar: a row for each month, the days of the month in a row, each in the
## column of its weekday, so that days line up in columns (weeks start on Monday).
##
##         Mo Tu We Th Fr Sa Su Mo Tu We Th Fr Sa Su Mo Tu We Th Fr Sa Su ...
##     Jan                01 02 03 04 05 06 07 08 09 10 11 12 ...                      2018
##     Feb       01 02 03 04 05 06 07 08 ...                                           2018
##
## A day is in the selection's style if a mark (an instant: when a selected activity started, say) falls on it, plain if
## only one of the background does (any activity started on it), and hidden if neither does.  Days are the days of
## the time zone given (the user's, for display).  Pure: the marks, the zone and the screen are parameters.
##
## Which months are shown is the `Detail`: those with a mark, every month from the first to the last, or every month from
## the first to this one; `skippedMonths` says how many the first leaves out, and the names of the months either side of
## a gap are in the warning style (with a `*` after them when there is no colour).
##
## With colour, a calendar may be *shaded* (`Shading`): each day's three columns (its two digits and the space after them)
## have the background of a third of the day, a number inside the style `NAME` (`<fitness <0.37 ...>>`) that the theme
## draws from a scale, its stops `NAME+0` ... `NAME+1` or `0` ... `1` (`core/theme`); the day's own style (marked, plain,
## hidden) is inside it.
##
## Without colour (a pipe, NO_COLOR) the cells are wider and carry marks, so nothing is lost: a day
## with a mark `" [34]"`, a day of the background `"  34 "`, a day with neither `"  -- "`.

import std/[algorithm, options, sequtils, sets, strformat, strutils, tables, times]
import ../../../core/markup
import ../../library/time/time
import ../../library/ui/[style, vocabulary]

{.push raises: [].}

type
  Detail* = enum
    ## Which months a calendar shows (`--detail N`).
    dtData = 1 ## those with a mark
    dtRange = 2 ## every month from the first with a mark to the last
    dtToNow = 3 ## every month from the first with a mark to this one

  Shading* = object
    ## The background of each third of each day, as a fraction of the way from the shade's stop 0 to its stop 1.
    style*: string ## the shade's style: "fitness"
    fractions*: Table[int, float] ## by `thirdKey`; a third that has none is not shaded

proc dayOf*(year: int, month: Month, day: int, zone: Timezone): Slice[int64] =
  ## A day on the zone's clock (Unix seconds), from its start to the start of the next: where the clocks go forward at
  ## midnight there is none, and the day starts at the first time there is.
  proc startOf(year: int, month: Month, day: int): int64 =
    dateTime(year, month, day, 0, 0, 0, 0, zone).toTime.toUnix

  let next = dateTime(year, month, day, 0, 0, 0, 0, utc()) + 1.days
  startOf(year, month, day) .. startOf(next.year, next.month, next.monthday)

func dayKey*(year: int, month: Month, day: int): int =
  ## A day, as a number: year * 10000 + month * 100 + day.
  year * 10000 + ord(month) * 100 + day

func thirdKey*(day, third: int): int =
  ## A third (0, 1, 2) of a day (`dayKey`).
  day * 3 + third

type Screen* = object
  drawing*: Drawing ## how the calendar is drawn (without colour, wider cells and marks)
  width*: Option[int] ## columns of the terminal; none: no limit (a file, a pipe)

const
  monthNames =
    ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  weekdayNames = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
  cells* = 37
    ## a month starting on a Sunday has 31 days in 37 cells (Monday-first weeks)
  labelWidth = 4
    ## the month's name and what follows it, before the first day: at least the longest name and the mark of a gap
    ## ("Mar*", checked when compiled)
  yearWidth = 5
    ## the year, to the right, after the last day (and its space: one, as after the month's name)

static:
  # (the label holds the longest name and a mark: `calendarLines`; the year has a space before it)
  doAssert labelWidth >= monthNames.mapIt(it.len).max + 1 and yearWidth >= 5

func coloured(s: Screen): bool =
  ## Whether the days are told apart by their styles (in colour, or as markup, which names them), not by a `*`.
  s.drawing != dwPlain

func cellWidth(s: Screen): int =
  ## The width of a day in the calendar: 3 with colour (the day is coloured), 5 without.
  (if s.coloured: 3 else: 5)

func calendarWidth*(s: Screen): int =
  ## How many columns a line of the calendar takes.
  labelWidth + cells * cellWidth(s) + yearWidth

func two(n: int): string =
  intToStr(n, 2)

type DayKind = enum
  dkNone ## nothing on it
  dkBackground ## a day of the background (an activity), not marked
  dkMarked ## a mark falls on it

func dayCell(day: int, kind: DayKind, s: Screen): Line =
  ## A day, by what falls on it.  With colour it is the two digits (the space after each day is the line's: see
  ## `calendarLines`); without, five columns, a marked day after a `*`, the stand-in of the selection (`line.asDrawn`).
  if s.coloured:
    case kind
    of dkMarked:
      ~"<{selectedStyle} {two(day)}>"
    of dkBackground:
      ~"{two(day)}"
    of dkNone:
      ~"<hide {two(day)}>"
  else:
    let text = (if kind == dkNone: "--" else: two(day))
    if kind == dkMarked:
      ~" <{selectedStyle} {text}> "
    else:
      ~"  {text} "

proc monthsOf(marks: seq[UnixTime], zone: Timezone): seq[int] =
  ## The months (year * 12 + month - 1) with a mark, in order.
  for t in marks:
    let d = t.toTime.inZone(zone)
    let m = d.year * 12 + ord(d.month) - 1
    if m notin result:
      result.add m
  result.sort

proc skippedMonths*(marks: seq[UnixTime], zone: Timezone): int =
  ## How many months between the first and the last have no mark (so a calendar of only
  ## the months with data leaves them out).
  let months = monthsOf(marks, zone)
  if months.len > 0:
    result = months[^1] - months[0] + 1 - months.len

proc monthsShown*(
    marks: seq[UnixTime], zone: Timezone, detail: Detail, now: UnixTime
): seq[int] =
  ## The months (year * 12 + month - 1) a calendar of the marks shows, in order.
  result = monthsOf(marks, zone)
  if result.len == 0:
    return
  case detail
  of dtData:
    discard
  of dtRange:
    result = toSeq(result[0] .. result[^1])
  of dtToNow:
    let d = now.toTime.inZone(zone)
    result = toSeq(result[0] .. max(result[^1], d.year * 12 + ord(d.month) - 1))

func shadeSpan(
    text: string, shading: Option[Shading], key: int, styles: seq[StyleName]
): Span =
  ## A column of a day: its third's number in the shade's style, if it has one, outside the day's own styles.
  if shading.isSome and key in shading.get.fractions:
    Span(
      text: text,
      styles:
        shaded(shading.get.style, shading.get.fractions.getOrDefault(key)) & styles,
    )
  else:
    Span(text: text, styles: styles)

func kindStyles(kind: DayKind): seq[StyleName] =
  case kind
  of dkMarked:
    @[selectedStyle]
  of dkBackground:
    @[]
  of dkNone:
    @[styleName"hide"]

proc calendarLines*(
    marks, background: seq[UnixTime],
    zone: Timezone,
    detail: Detail,
    now: UnixTime,
    screen: Screen,
    shading = none(Shading),
): seq[Line] =
  ## The calendar of the marks, over the days of the `background`: a header of weekday names, then a row for each month
  ## the `detail` asks for, shaded if `shading` is given (and there is colour).  If the lines are wider than the screen, a
  ## warning comes first and each line is cut to the screen.
  if marks.len == 0:
    return
  let shading = (if screen.coloured: shading else: none(Shading))
  proc daysOf(ts: seq[UnixTime], zone: Timezone): HashSet[int] =
    ## the days the instants fall on: year*10000 + month*100 + day
    for t in ts:
      let d = t.toTime.inZone(zone)
      result.incl d.year * 10000 + ord(d.month) * 100 + d.monthday

  let listed = daysOf(marks, zone)
  let active = daysOf(background, zone)
  let months = monthsShown(marks, zone, detail, now) # year*12 + (month - 1)
  let cw = cellWidth(screen)
  let margin = " ".repeat(labelWidth)
  var header: Line = ~"{margin}"
  for k in 0 ..< cells:
    let name = weekdayNames[k mod 7]
    header.add (if screen.coloured: ~"{name} " else: ~"  {name} ")
  result.add header
  for m in months:
    let year = m div 12
    let month = Month(m mod 12 + 1)
    let offset = ord(getDayOfWeek(1, month, year)) # Monday is 0
    let days = getDaysInMonth(month, year)
    # the months either side of a gap are marked: names in the warning style (a "*" without colour)
    let gap =
      months.find(m) > 0 and m - months[months.find(m) - 1] > 1 or
      months.find(m) < months.high and months[months.find(m) + 1] - m > 1
    # the label, `labelWidth` columns, never shaded: the name, then (without colour) a * if the month is beside a gap, then
    # spaces (two spans, the name and the rest, like every cell: its two columns and the space)
    let name = monthNames[m mod 12]
    let mark = (if not screen.coloured and gap: "*" else: "")
    var line: Line =
      (if screen.coloured and gap: ~"<warn {name}>"
      else: ~"{name}") & ~"{mark}{' '.repeat(labelWidth - name.len - mark.len)}"
    for k in 0 ..< cells:
      let day = k - offset + 1
      if day < 1 or day > days:
        if screen.coloured:
          line.add [span("  "), span(" ")]
        else:
          line.add ~"{' '.repeat(cw)}"
      else:
        let key = dayKey(year, month, day)
        let kind =
          if key in listed:
            dkMarked
          elif key in active:
            dkBackground
          else:
            dkNone
        if shading.isSome:
          # the two digits and the space after them, each in its third's shade, the day's own style over the digits
          let digits = two(day)
          line.add shadeSpan($digits[0], shading, thirdKey(key, 0), kindStyles(kind))
          line.add shadeSpan($digits[1], shading, thirdKey(key, 1), kindStyles(kind))
          line.add shadeSpan(" ", shading, thirdKey(key, 2), @[])
        else:
          line.add dayCell(day, kind, screen)
          if screen.coloured:
            line.add ~" " # (the space after each day: see below)
    if screen.coloured:
      # a space next to a marked day is marked too, so that a marked day, or a run of them, is a band (" 05 06 "), not
      # the digits and the space after them
      for i in 1 ..< line.high:
        if line[i].text == " " and (
          line[i - 1].styles == @[selectedStyle] or
          line[i + 1].styles == @[selectedStyle]
        ):
          line[i] = span(" ", selectedStyle)
    line.add ~"{($year).align(yearWidth)}"
    result.add line
  if screen.width.isSome and calendarWidth(screen) > screen.width.get:
    result = result.mapIt(it.truncated(screen.width.get))
    result.insert ~"<warn the calendar needs {calendarWidth(screen)} columns and the screen has {screen.width.get}: the lines are cut>",
      0

func legendLine*(shading: Shading, label: string, lo, hi: float): Line =
  ## What the shade shows: "shade: fitness of default, 12.3 ▕(the colours)▏ 1254.1".
  result = ~"shade: {label}, {lo:.1f} "
  for i in 0 .. 15:
    result.add Span(text: " ", styles: shaded(shading.style, i / 15))
  result.add ~" {hi:.1f}"
