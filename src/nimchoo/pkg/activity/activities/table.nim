## The listing `nch activities` prints: a row for each activity and a last line with the totals.  Pure (the time zone is
## a parameter, the rows are styled lines), so tests need no database or terminal.  An activity is said the standard way
## (describe.nim); its figures are those of the values listed (`subject/values`: those shown unless told otherwise, the
## distance and the active time, and those the command line used), each written as its quantity says; the tags that
## `--tags` matched and the path that `--paths` found have columns too (`Searched`).
##
##     start             sport    distance  active  from
##     2018-03-04 09:12  cycling   102.7km   4h41m  Providencia / Lo Barnechea and back
##     2018-07-26 17:40  cycling     5.5km  22m05s  Providencia
##     done: 2 of 1,310 activities, 108.2km, 5h03m

import std/[algorithm, math, options, sequtils, strutils, tables, times]
import ../../../core/[globals, ids, markup, tabular]
import ../../library/geo/position
import ../../library/time/time
import ../../library/ui/[style, units, vocabulary]
import ../../spine/importer/describe
import ../../registry/subject/values
export describe, units

{.push raises: [].}

type ListRow* = object
  id*: ActivityId
  startT*, endT*: UnixTime
  sport*, subSport*: string ## "" if not recorded
  figures*: seq[seq[float]]
    ## the figures of the values listed (the columns: `values.columnsOf`), in their order: one, or none (not recorded),
    ## or for a value of one item, those of its rows (a climb ridden twice), oldest first
  path*: string ## where the file was imported from (its name if not known)
  place*: Option[string] ## where it started, as text (none if not known)
  name*: Option[string] ## what it is called (none if nothing)
  position*: string ## its start as `startText` (no GPS if it has none)
  selected*: bool ## it is in the selection (of the current user)
  tags*: seq[string]
    ## its tags: all for `-v`, those `--tags` matched for its column (`Searched`), else none read (a tag holds no space)

type Searched* = object
  ## the filters by text a listing was asked for that have a column, as a value used has: what was searched for is shown
  tags*: bool ## `--tags`: the tags that matched
  paths*: bool ## `--paths`: the path of the file

func startText*(lat, lon: Option[float]): string =
  ## Where an activity started, as every position is written (`geo/position`: "-33.4362,-70.6090", which Google Maps
  ## takes too); "no GPS" if there is no start.
  if lat.isNone or lon.isNone:
    return noGps
  positionText((lon: lon.get, lat: lat.get))

const transition = "transition" ## the sport of the gaps between the legs of a triathlon

func info*(r: ListRow, verbose = false): ActivityInfo =
  ## The row as the standard description takes it.  ("no GPS" is said only if verbose: otherwise the positions are not
  ## read.)
  ActivityInfo(
    startT: r.startT,
    endT: r.endT,
    sport: r.sport,
    subSport: r.subSport,
    place: r.place,
    name: r.name,
    path: r.path,
    noPositions: verbose and r.position == noGps,
  )

func isTransition(r: ListRow): bool =
  r.sport == transition

func stray(r: ListRow, v: Value, xs: seq[float]): bool =
  ## A figure under the value's `strayBelow` (a distance that shows as "0.0", an active time under 30 s): often a stray
  ## recording, so the number is marked.  Not for transitions, which are like that.
  not r.isTransition and v.strayBelow.isSome and xs.anyIt(it < v.strayBelow.get)

proc activityText*(r: ListRow, zone: Timezone): string =
  ## One activity in a sentence, the standard way: "2019-05-21 14:04-14:05 (running)".
  activityLine(info(r), zone)

const firstFigure* = 2 ## the first column of the figures (after the start and the sport)

func around*(r: ListRow): seq[StyleName] =
  ## The styles of the whole row: a transition, or in the selection.
  if r.isTransition:
    @[styleName"hide"]
  else:
    selectedIf(r.selected)

proc cells*(
    r: ListRow, info: ActivityInfo, columns: seq[Value], zone: Timezone, verbose: bool
): seq[Line] =
  ## The cells of the activity (`info`, of the row): the start, the sport, the figure of each value of `columns`, "from"
  ## (and the path if `verbose`); what is not recorded in `hide`, a stray figure in `warn` (but in a row in a style of
  ## its own).
  doAssert r.figures.len == columns.len
  result = activityCells(info, zone, verbose).mapIt(plain(it))
  var warned: seq[int] # the columns of the figures that are stray
  for k, v in columns:
    let xs = r.figures[k]
    var cell = (if xs.len == 0: plain(notRecorded) else: newSeq[Span]())
    for i, x in xs:
      cell.add (
        if i == 0: lineOf(written(v.quantity, x))
        else: ~" {written(v.quantity, x)}"
      )
    result.insert(cell, firstFigure + k)
    if r.stray(v, xs):
      warned.add firstFigure + k
  for c, cell in result.mpairs:
    let text = cell.plainText
    var style = none(StyleName) # (plain; a row in a style of its own has no others)
    if not (r.isTransition or r.selected):
      if text == notRecorded or text == noGps:
        style = some(styleName"hide")
      elif c in warned:
        style = some(styleName"warn")
    if style.isSome:
      cell = cell.mapIt(Span(text: it.text, styles: @[style.get] & it.styles))

proc table*(
    rows: seq[ListRow],
    columns: seq[Value],
    zone: Timezone,
    verbose: bool,
    room: Room,
    groups: seq[int] = @[],
    shown = Searched(),
): Ruled =
  ## The header and a line for each row, as an unlined table (`core/tabular.nim`, the last column wrapped to the room;
  ## the figures to the right): the start, the sport, the figure of each value of `columns` (the rows' `figures`), and
  ## "from" (the place and the name) of each activity (describe.nim), and if `verbose` the sub-sport after the sport,
  ## the tags (each in `tag`), and the path of the file last.  Without `verbose`, a column of `shown` is there too: the
  ## tags that matched, the path.  No lines at all if there are no rows.
  ##
  ## Styles: a row in the selection is `select` all through (a band, the lines between the columns too); a transition
  ## row is `hide` all through; "-" (not recorded) is `hide`; a figure under its value's `strayBelow` is `warn`.
  ## `groups` (each row's group: rides that overlap) shades every other group, not every other row
  ## (`tabular.ruledRows`).
  if rows.len == 0:
    return
  var header = activityHeadings
  header.insert(columns.mapIt(it.name), firstFigure)
  let (withTags, withPath) = (verbose or shown.tags, verbose or shown.paths)
  if withTags:
    header.add "tags"
  if withPath:
    header.add "path"
  var table = grid(header)
  for k, r in rows:
    var line = r.cells(info(r, verbose), columns, zone, verbose)
    if withPath and not verbose: # (`activityCells` gives the path for `verbose`)
      line.add plain(r.path)
    if withTags:
      # (each tag in `tag`, over the row's style: in the selection, reverse video in its colour)
      var tags: Line
      for k, t in r.tags:
        if k > 0:
          tags.add span(" ")
        tags.add ~"<tag {t}>"
      line.insert(
        tags,
        if withPath:
          line.len - 1
        else:
          line.len,
      ) # (before the path)
    table.rows.add row(
      line, r.around, same = k > 0 and groups.len > 0 and groups[k] == groups[k - 1]
    )
  ruledRows(table, room)

func bySport*(sports: openArray[string]): seq[(string, int)] =
  ## How many of each sport, the most first, then by name.
  var n = initCountTable[string]()
  for s in sports:
    n.inc s
  for sport, k in n:
    result.add (sport, k)
  result.sort(
    proc(a, b: (string, int)): int =
      result = cmp(b[1], a[1])
      if result == 0:
        result = cmp(a[0], b[0])
  )

func footerDetail(rows: seq[ListRow], columns: seq[Value]): Line =
  ## "; 2,013.4km, 4d02h12m, ascent +9,120m (of 14) (13 running, 2 swimming)": the total of each value that has one
  ## (`totalText`), and how many of each sport if there are several (a sport not recorded is "none"); "" for no rows.
  if rows.len == 0:
    return
  var totals: seq[Line]
  for k, v in columns:
    doAssert v.item.isNone or v.total == toNone,
      "a value of one item, with several figures a row, has no total"
    let xs = rows.filterIt(it.figures[k].len > 0).mapIt(it.figures[k][0])
    if xs.len == 0:
      continue
    case v.total
    of toSum:
      totals.add totalText(v, sum(xs), xs.len, rows.len)
    of toMax:
      totals.add totalText(v, max(xs), xs.len, rows.len)
    of toNone:
      discard
  result = totalsTail(totals)
  var sports: seq[string]
  for r in rows:
    sports.add(if r.sport.len > 0: r.sport else: "none")
  let parts = bySport(sports)
  if parts.len > 1:
    let text = parts.mapIt(count(it[1]) & " " & it[0]).join(", ")
    result.add ~" ({text})"

func footerLine*(
    rows: seq[ListRow], columns: seq[Value], choices = none(int), isSelection = false
): Line =
  ## The last line (`footer`) as styled spans, after "done: " like the end of an import: "done: 11 of 1,113 activities,
  ## 1,057.9km, 2d10h52m", the count in the selection's style when the rows listed are the selection (`isSelection`:
  ## with no criteria, or just saved with `--select`), so that nothing more need be said.
  doneLine(
    listDone(
      rows.len,
      choices,
      "activity",
      "activities",
      isSelection,
      footerDetail(rows, columns),
    )
  )
