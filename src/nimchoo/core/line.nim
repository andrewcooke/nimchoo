## Styled text: a line is a list of spans, each a piece of text in the styles it is in (the outermost first; none: plain
## text).  A style is a name; what it looks like is the theme's to say (`theme.nim`), so the same line is drawn in whatever
## theme is in force, and with or without colour (`ui/style.render()`).  Lines, not strings full of escape codes, so that
## they can be measured, wrapped, cut to a width and laid out in tables (`tabular.nim`) without splitting a code.  The one kind
## of styled text: the usages, the views and the messages are all made of it (markup, `~"..."` of `core/markup`, makes it too).
##
## The styles the program uses are one list (`programStyles`), and a name written in the code is checked against it when it
## is compiled (`span("failed", "bad")`, `styleName"select"`): a misspelt style is a compile error.  The built-in themes
## define them all (a test checks); a theme that lacks one draws its text as the text around it.

import std/[sequtils, strutils]
from std/unicode import `$`, `==`, isAlpha, Rune, runes, toUTF8
import ./columns

{.push raises: [].}

const
  baseStyles* = [
    "em", "hide", "select", "good", "bad", "warn", "code", "file", "tag", "gold",
    "silver", "bronze", "alt", "cursor", "jump", "sort", "sorted", "fold", "source",
    "unit", "title", "match", "key", "place", "ctxt", "start", "finish",
  ]
    ## the styles the program uses, each for one thing (plain text is in none: the theme's base): `em` what to read first (titles,
    ## headings); `title` the top line of a page of the summary (a band across the window); `hide` the bookkeeping, what was not recorded, the lines of tables; `select` the selection and nothing
    ## else; `good` done; `bad` failed, deleted; `warn` advisory; `code` literal text (a command, an option, a name in
    ## the program: what is between backticks); `file` the path of a file or a directory; `tag` a tag (reverse video and
    ## no colour of its own, so that a tag in a selected row is in the selection's colour: styles stack); `gold`,
    ## `silver` and `bronze` the first three places of a figure (`ranks`; backgrounds, as on Strava's medals); `alt` every other
    ## row of a table that asks for it (`alternated`); `cursor` the window's cursor, a cell or a header (`ui/window`: not `select`, which is the selection); `jump` a cell the window opens (a climb's name: Enter on it shows its summary); `sort` a heading that sorts its table (Enter on it); `sorted` the one it is sorted by; `fold` the mark of a section's state (`+ - =`); `source` the row of the thing a summary was opened from; `unit` the unit of a number (`km` of `63.7km`: `Amount`); `match` what the window searched for, where it is; `key` a number written in the colour of a drawing's dots, which it explains (it is more solid than they are, so a theme may make it fainter to look the same: `gradient+key`); `place` the name of a place on a map; `ctxt` what is only there to say where the rest is (the roads on a map); `start` and `finish` the discs on it, where the route begins and ends
  lineStyle* = "hide"
    ## the style of the lines of a table or a tree (the box-drawing characters, `│ ─ ┼ └`), which what draws them puts
    ## them in (`ruled`, the tree of packages)
  codeStyle* = "code"
    ## the style of literal text (`` `nch climbs` `` in `~"..."` is `<code nch climbs>`): in colour the style marks it;
    ## without colour, and inside a warning or a failure, backticks round it do (`text`, `theme.render`)
  messageStyles* = ["warn", "bad"]
    ## the styles of a warning and a failure: what is in them is drawn all in them, backticks and all (no `code` inside,
    ## `ticked`), so that a message is one colour
  altStyle* = "alt"
    ## every other row of a table that asks for it (`alternated`) is inside it: a theme says what changes there (`alt`,
    ## `alt+code` ...)

const fillStyle* = "fill"
  ## where a line may be widened (`widened`): its text (a space in markup if written empty, `<fill>`) is the least there
  ## is, and room is added as more of its last character (a space if it has none) (`ruled` puts the gaps between columns in it); not drawn differently
  ## (a theme may say otherwise)

const layoutStyles* = @[fillStyle]
  ## the styles that say how a line is laid out (where room is added), not what it looks like

const markupEscaped* = {'<', '>', '`', '\\'}
  ## the characters that markup reads (`markup.parseMarkup`), and so writes after a backslash for themselves

func emptyText*(name: string): string =
  ## What a style written with nothing in it holds (`<em>`): a space for `fill`, so that `a<fill>b` is `a b` until
  ## widened; nothing for any other.
  (if name == fillStyle: " " else: "")

const programStyles* = baseStyles
  ## the styles the program uses: the names in the code are checked against these

type
  StyleName* = distinct string ## the name of a style

  Span* = object
    text*: string
    styles*: seq[StyleName] ## the outermost first; none: plain text

  Line* = seq[Span]

func `==`*(a, b: StyleName): bool {.borrow.}
func `$`*(s: StyleName): string {.borrow.}

type Amount* = distinct string
  ## a number written with its unit, as `ui/units` writes it ("63.7km", "+89m", "4h41m", "7.4%", "50.8km@2h51m18s"): its
  ## units (the letters and `%`) in `unit` where it is shown (`lineOf`, and as a value in markup), its text elsewhere
  ## (`$`: a file, the log).  It holds only numbers and units: every letter in it is drawn as a unit, so a phrase with
  ## one in it ("top 4%") is a line

func `$`*(f: Amount): string {.borrow.}
func `==`*(a, b: Amount): bool {.borrow.}

func isUnit(r: Rune): bool =
  ## Whether the character is of the unit of a figure, not its number: a letter, `%` or `°` (`18°C`).
  r.isAlpha or r == Rune('%') or r == Rune(0xB0)

func spansOf(f: Amount, styles: seq[StyleName]): seq[Span] =
  ## The figure in `styles`, its units inside `unit` too.
  for r in ($f).runes:
    let unit = r.isUnit
    if result.len == 0 or (StyleName("unit") in result[^1].styles) != unit:
      result.add Span(styles: (if unit: styles & StyleName("unit") else: styles))
    result[^1].text.add r.toUTF8

func lineOf*(f: Amount): Line =
  ## The figure as shown, its units in `unit`.
  spansOf(f, @[])

func greatest*(f: Amount): Line =
  ## "⌈49.7kmh": the greatest of what the figures beside it are of (as in APL, where `⌈` is the greater), the sign in
  ## `hide`.
  Span(text: "⌈", styles: @[StyleName("hide")]) & lineOf(f)

func heldSpans*[T](x: T, styles: seq[StyleName]): seq[Span] =
  ## A value in markup, in `styles`: its text (`$`, as `fmt` writes it) (a `Amount` has its units in `unit`: `spansOf`).
  when T is Amount:
    spansOf(x, styles)
  elif T is string:
    @[Span(text: x, styles: styles)]
  else:
    @[Span(text: $x, styles: styles)]

func spansJoined*(parts: openArray[seq[Span]]): Line =
  ## A line of markup that holds values: the spans of each of its spans (`joinedSpans`).
  for p in parts:
    result.add p

func joinedSpans*(parts: openArray[seq[Span]], styles: seq[StyleName]): seq[Span] =
  ## The spans of one span of markup, its text and its values (`heldSpans`), those side by side in the same styles one;
  ## one empty span if there is no text (`<em>`).
  for part in parts:
    for sp in part:
      if result.len > 0 and result[^1].styles == sp.styles:
        result[^1].text.add sp.text
      elif sp.text.len > 0 or sp.styles != styles:
        result.add sp
  if result.len == 0:
    result.add Span(text: "", styles: styles)

const
  ellipsis = "…"
  dot* = "·" ## between figures written as one (`dotted`)
  at* = "@" ## between a figure and the one it was at (`figureAt`)

template styleName*(name: static string): StyleName =
  ## The style `name`, which must be one the program uses (`programStyles`, checked when compiled).
  static:
    doAssert name in programStyles,
      "no style '" & name & "' (the program uses " & programStyles.join(", ") & ")"
  StyleName(name)

func anyStyle*(name: string): StyleName =
  ## The style `name`, whatever it is: for markup read while the program runs (a theme may define styles of its own).
  StyleName(name)

func shaded*(name: string, k: float): seq[StyleName] =
  ## The number `k` (0 to 1, clipped) inside the style `name`: drawn from a scale of the theme (`theme.nim`), `fitness`'s if
  ## it has one: `@[fitness, 0.37]`.  Two decimals: a hundred steps, more than an eye tells apart, and names that read
  ## well in a test.
  doAssert name.len > 0
  @[StyleName(name), StyleName(formatFloat(clamp(k, 0.0, 1.0), ffDecimal, 2))]

func span*(text: string): Span =
  ## A piece of plain text.
  Span(text: text)

func span*(text: string, style: StyleName): Span =
  ## A piece of text in a style.
  Span(text: text, styles: @[style])

template span*(words: string, style: static string): Span =
  ## A piece of text in the style named (checked when compiled).
  span(words, styleName(style))

template span*(words: string, outer, inner: static string): Span =
  ## A piece of text in one style inside another (`span("5", "bad", "em")`).
  Span(text: words, styles: @[styleName(outer), styleName(inner)])

const noBreak* = "\u00A0"
  ## a space that a line is not broken at when it is wrapped (`unbroken`); drawn as a space (`theme.render`)

func unbroken*(text: string): string =
  ## `text` kept on one line when it is wrapped: an item of a list ("route (importer)").
  text.replace(" ", noBreak)

func within*(line: Line, style: StyleName): Line =
  ## The line with `style` outside the styles of each span (a message in `bad` or `warn`: `theme.render` draws it in one
  ## colour, its literal text with backticks).
  for s in line:
    result.add Span(text: s.text, styles: @[style] & s.styles)

func plain*(text: string): Line =
  ## A line of text with no style.
  @[span(text)]

func codeList*(names: openArray[string], between = ", "): Line =
  ## Names that are typed (subjects, sort keys, shades), each as literal text (`code`), with plain text `between`: a
  ## list is never joined into one string first, which would make it plain text in a line.
  for k, n in names:
    if k > 0:
      result.add span(between)
    result.add span(n, styleName(codeStyle))

func width*(line: Line): int =
  ## Columns the line takes in a terminal (`columns`: a wide character two, a combining mark none).
  for s in line:
    result += s.text.columns

func isCode*(s: Span): bool =
  ## Whether the span is literal text (`codeStyle`).
  for st in s.styles:
    if string(st) == codeStyle:
      return true

func joined*(line: Line): Line =
  ## The spans side by side that have the same styles made one; empty ones dropped.
  for s in line:
    if s.text.len == 0:
      continue
    if result.len > 0 and result[^1].styles == s.styles:
      result[^1].text.add s.text
    else:
      result.add s

type Drawing* = enum
  ## what is seen of the styles where text is drawn, as what lays it out must know (the stand-ins take columns)
  dwColour ## every style is seen (in the theme's colours, or named, as markup)
  dwPlain
    ## no style is seen, but those that must be have a stand-in in the text (`asDrawn`): literal text between
    ## backticks, a `*` before the selection

type Painting* = enum
  ## how a stream's lines are written, once laid out and drawn (`theme.Paint`): what is laid out is the same for all
  ## but the stand-ins (`drawing`)
  pnColour ## in the theme's colours
  pnPlain ## without colour, with the stand-ins (`dwPlain`)
  pnMarkup
    ## as markup (`nch --no-style`): laid out as in colour, then each line written as the markup that makes it
    ## (`markupOf`), so that every style a theme is asked for is named where it is

func drawing*(p: Painting): Drawing =
  ## What is seen of the styles, as lines are laid out for the painting: plain without colour, otherwise colour.
  case p
  of pnColour, pnMarkup: dwColour
  of pnPlain: dwPlain

const unbounded* = 1_000_000
  ## the columns of a room that wraps nothing and widens nothing (a table at its natural width), and the rows of one
  ## that is not a window

type Room* = object
  ## Where a line is to be drawn, as what lays it out (a table, wrapped text) needs to know: how wide it may be, and how
  ## it is drawn there (without colour the stand-ins make it wider than its characters); and the rows of the window it
  ## is in, for what is drawn to fit them.
  columns*: int
  rows*: int ## the window's, its status line among them; `unbounded`, printed
  drawing*: Drawing

func room*(columns: int, drawing = dwColour, rows = unbounded): Room =
  ## Room of `columns`, in colour unless said, in a window if it has `rows`.
  Room(columns: columns, rows: rows, drawing: drawing)

func sized*(r: Room, columns: int): Room =
  ## The room `columns` wide, drawn as it is (a column of a table, text beside a mark).
  room(columns, r.drawing, r.rows)

func boundless*(r: Room): Room =
  ## The room without bounds, drawn as it is.
  room(unbounded, r.drawing)

func widens*(r: Room): bool =
  ## Whether what is narrower than the room is widened to it where it says (`fill`): the room has a width (a window's).
  r.columns < unbounded

func inMessage(s: Span): bool =
  ## Whether the span is in a warning or a failure (`messageStyles`), which is one colour.
  for st in s.styles:
    if $st in messageStyles:
      return true

func ticked(s: Span, drawing: Drawing): bool =
  ## Whether the span is drawn between backticks: literal text without colour, and in a warning or a failure always (a
  ## message is one colour, so the backticks mark it there).
  s.isCode and (drawing == dwPlain or s.inMessage)

func markupOf*(line: Line): string =
  ## The line written as markup, which reads back as the line (`markup.parseMarkup`): a style opened (`<name `) where the
  ## first span in it starts and closed (`>`) after the last, a span of nothing (or of
  ## `fill`'s one space) as `<name>`, and `markupEscaped` after a backslash.  Literal text is `<code ...>`, not between
  ## backticks, so that every style is named.
  var open: seq[StyleName]
  for s in line:
    let styles = s.styles
    let empty = styles.len > 0 and s.text == emptyText($styles[^1])
    var common = 0
    while common < min(open.len, styles.len) and open[common] == styles[common]:
      inc common
    if s.text.len == 0 and (empty and common == styles.len or not empty):
      continue # (nothing, in styles that are open: nothing to write)
    if empty and common == styles.len:
      dec common # (`fill`'s space: written `<fill>`, so its style is opened here)
    for _ in common ..< open.len:
      result.add '>'
    open.setLen(common)
    for st in styles[common ..^ (1 + ord(empty))]:
      result.add "<" & $st & " "
      open.add st
    if empty:
      result.add "<" & $styles[^1] & ">"
    else:
      for c in s.text:
        if c in markupEscaped:
          result.add '\\'
        result.add c
  for _ in open:
    result.add '>'

type Drawn* = distinct Line
  ## A line as it is drawn (`asDrawn`): its stand-ins in its text, so that its text is what is drawn, column for column,
  ## and what is left is to colour it from its styles, or name them, as markup (`theme.drawn`).  A type of its own, so that a line
  ## is drawn once (the window cuts drawn lines, and adds its marks to them).

func spans*(d: Drawn): Line =
  ## The drawn line's spans: its text, in the styles it is coloured in.
  Line(d)

func asDrawn*(line: Line, drawing: Drawing): Drawn =
  ## The line with the stand-ins it is drawn with in its text, so that its text is what is drawn, column for column (to
  ## measure it, `drawnWidth`, or cut it at a column, `sliced`): literal text between backticks where it is `ticked`, and
  ## without colour a `*` before each run of the selection (`select`), as a selected row, a day of the calendar or the
  ## count of a list that is the selection (brackets are the window's cursor).  A span so marked no longer has the style its stand-in stands for, which
  ## would mark it again.  Spans of the same styles side by side are one, so a phrase of code wrapped into words has its
  ## backticks at its ends.
  let select = anyStyle("select")
  let spans = joined(line)
  var drawn: Line
  for k, s in spans:
    var s = s
    if s.ticked(drawing):
      s = Span(text: '`' & s.text & '`', styles: s.styles.filterIt($it != codeStyle))
    if drawing == dwPlain and select in s.styles:
      if k == 0 or select notin spans[k - 1].styles:
        s.text = "*" & s.text
      s.styles = s.styles.filterIt(it != select)
    drawn.add s
  Drawn(drawn)

func lead*(styles: seq[StyleName], drawing: Drawing): int =
  ## The columns that the stand-ins of `styles` put before text in them (1 for the selection without colour: `*`), for a
  ## layout that keeps lines with and without them lined up (`ruled`).
  asDrawn(@[Span(text: "x", styles: styles)], drawing).spans[0].text.find('x')

func drawnText*(line: Line, drawing: Drawing): string =
  ## The line's text as it is drawn (without the codes of its colours, with its stand-ins: `asDrawn`).  What every
  ## layout measures (`drawnWidth`), so that what is drawn lines up.
  for s in asDrawn(line, drawing).spans:
    result.add s.text

func drawnWidth*(line: Line, drawing: Drawing): int =
  ## Columns the line takes as it is drawn (`drawnText`).
  drawnText(line, drawing).columns

func drawnWidth*(line: Line, room: Room): int =
  ## Columns the line takes as it is drawn in `room`.
  drawnWidth(line, room.drawing)

func text*(line: Line): string =
  ## The line's text, without any styling (what it measures and holds).
  for s in line:
    result.add s.text

func plainText*(line: Line): string =
  ## The line as it is drawn without colour, and as it is logged: with its stand-ins (`asDrawn`).
  drawnText(line, dwPlain)

func truncated*(line: Line, maxWidth: int): Line =
  ## The line cut to `maxWidth` columns; if it was cut, it ends in an ellipsis.
  if maxWidth <= 0:
    return @[]
  if line.width <= maxWidth:
    return line
  var room = maxWidth - 1 # the ellipsis takes a column
  for s in line:
    if room <= 0:
      break
    let n = s.text.columns
    if n <= room:
      result.add s
      room -= n
    else:
      result.add Span(text: s.text.firstColumns(room), styles: s.styles)
      room = 0
  if result.len > 0:
    result.add Span(text: ellipsis, styles: result[^1].styles)
  else:
    result.add span(ellipsis)

func sliced*(line: Line, first, last: int): Line =
  ## The columns `first ..< last` of the line (`columns`; a wide character that crosses either edge is a space for each of
  ## its columns inside), each piece in the styles it was in.
  var at = 0 # the column the next character starts at
  for s in line:
    var text = ""
    for r in s.text.runes:
      let w = columns(r)
      let ends = at + w
      if w == 0:
        if at > first and at <= last and text.len > 0:
          text.add r.toUTF8 # (a mark stays with the character before it)
      elif at >= first and ends <= last:
        text.add r.toUTF8
      elif ends > first and at < last:
        text.add " ".repeat(min(ends, last) - max(at, first))
      at = ends
    if text.len > 0:
      result.add Span(text: text, styles: s.styles)
    if at >= last:
      break

func isBetween(text: string): bool =
  ## Whether `text` is only what goes between the columns of a table: spaces and box-drawing characters (U+2500 to U+257F).
  for r in text.runes:
    if int32(r) != int32(' ') and int32(r) notin 0x2500'i32 .. 0x257F'i32:
      return false
  true

func filling*(text: string, styles: seq[StyleName] = @[]): Span =
  ## `text` where room may be added (`fillStyle`), in `styles` too.
  Span(text: text, styles: @[anyStyle(fillStyle)] & styles)

func widened*(lines: seq[Line], extra: int): seq[Line] =
  ## The lines, each with `extra` more columns (fewer, if it is negative), shared among its spans in `fillStyle` by their
  ## place in it: the k-th of every line gets as many as the others' k-th, the first ones one more when they do not
  ## divide; a line with fewer gets less (so the columns of a table, whose row with an empty last cell has no last gap,
  ## stay lined up).  A span keeps one character at least.  Nothing in `fillStyle`: the line as it is.
  func isSpace(s: Span): bool =
    anyStyle(fillStyle) in s.styles

  let most = lines.mapIt(it.countIt(it.isSpace)).foldl(max(a, b), 0)
  let amount = abs(extra)
  for l in lines:
    var line = l
    var k = 0
    for s in line.mitems:
      if s.isSpace and amount > 0:
        let change = amount div most + (if k < amount mod most: 1 else: 0)
        var runes: seq[Rune]
        for r in s.text.runes:
          runes.add r
        if extra > 0:
          let fill = (if runes.len > 0: $runes[^1] else: " ")
          s.text.add fill.repeat(change)
        else:
          s.text = $runes[0 ..< max(1, runes.len - change)]
        inc k
    result.add line

func merged*(line: Line): Line =
  ## The line with the spans that have the same styles side by side made one (empty ones dropped), and the plain spaces
  ## (and lines of a table) between two spans in the selection's style in that style: so that the selection (a row of it,
  ## the columns about it) is one band, without gaps between the columns.  (Only the selection: two names of packages side
  ## by side stay two.)
  func between(s: Span): bool =
    s.text.isBetween and s.styles.allIt(string(it) == fillStyle)

  var spans = joined(line)
  var i = 1
  while i < spans.high:
    var j = i # (a run of spaces and lines: a gap between columns is three spans)
    while j < spans.high and spans[j].between:
      inc j
    if j > i and styleName"select" in spans[i - 1].styles and
        spans[i - 1].styles == spans[j].styles:
      for k in i ..< j:
        spans[k].styles = spans[i - 1].styles & spans[k].styles
    i = max(j, i + 1)
  joined(spans)

func stripped*(line: Line): Line =
  ## The line without the spaces at its end.
  result = line.merged
  while result.len > 0:
    result[^1].text = result[^1].text.strip(leading = false)
    if result[^1].text.len > 0:
      break
    result.setLen(result.len - 1)

func alternated*(line: Line): Line =
  ## The line inside `alt` (once): a row of a table told from its neighbours (`tabular.ruledRows(alternate)`), whatever the
  ## theme makes of it.
  for s in line:
    if StyleName(altStyle) in s.styles:
      result.add s
    else:
      result.add Span(text: s.text, styles: @[StyleName(altStyle)] & s.styles)

func wrapped*(line: Line, room: Room): seq[Line] =
  ## The line broken into lines that take at most `room.columns` as they are drawn there (`drawnWidth`) at spaces (a longer word has a line of its own, a newline
  ## starts a new line, two spaces after a full stop stay two unless the line ends there); each word keeps its styles, and
  ## a space between two words in the same style is in it too (a phrase in a style is not broken by plain spaces).  What
  ## is typed (a `code` span: `--zones PCT,PCT...`) is not broken unless it is wider than the room.
  let columns = room.columns
  var paragraphs: seq[seq[Line]] =
    @[@[newSeq[Span]()]] # paragraphs of words, a word being spans
  for s in line:
    var piece = ""
    let whole = StyleName(codeStyle) in s.styles and @[s].drawnWidth(room) <= columns
    for ch in s.text:
      if ch == ' ' and not whole:
        paragraphs[^1][^1].add Span(text: piece, styles: s.styles)
        piece = ""
        paragraphs[^1].add newSeq[Span]()
      elif ch == '\n':
        paragraphs[^1][^1].add Span(text: piece, styles: s.styles)
        piece = ""
        paragraphs.add @[newSeq[Span]()]
      else:
        piece.add ch
    paragraphs[^1][^1].add Span(text: piece, styles: s.styles)
  for words in paragraphs:
    var current: Line
    var started = false
    for word in words:
      if not started:
        current = word
        started = true
        continue
      let between =
        if current.len > 0 and word.len > 0 and current[^1].styles == word[0].styles:
          current[^1].styles
        else:
          @[]
      let longer = current & @[Span(text: " ", styles: between)] & word
      if longer.drawnWidth(room) <= columns:
        current = longer
      elif word.width == 0:
        discard
          # (the second space after a full stop, at the end of a full line: no line starts with a space)
      else:
        result.add current.stripped
        current = word
    result.add current.stripped

func `&`*(a, b: Drawn): Drawn =
  ## The drawn lines side by side.
  Drawn(a.spans & b.spans)

func width*(d: Drawn): int =
  ## Columns the drawn line takes.
  d.spans.width

func sliced*(d: Drawn, first, last: int): Drawn =
  ## The columns `first ..< last` of the drawn line (`sliced`).
  Drawn(d.spans.sliced(first, last))

func padded*(d: Drawn, columns: int): Drawn =
  ## The drawn line with spaces after it up to `columns`, so that it covers what is under it (a box over a page).
  Drawn(d.spans & @[span(" ".repeat(max(0, columns - d.width)))])

func truncated*(d: Drawn, maxWidth: int): Drawn =
  ## The drawn line cut to `maxWidth` columns, ending in an ellipsis if it was cut (`truncated`).
  Drawn(d.spans.truncated(maxWidth))

func text*(d: Drawn): string =
  ## The drawn line's text: what is drawn.
  d.spans.text

func figureAt*(figure, where: Line): Line =
  ## A figure and what it was at, written as one: a time and its speed, "29m53s@25.0kmh"; a distance and its time.
  figure & @[span(at)] & where

func dotted*(parts: varargs[Line]): Line =
  ## Figures written as one, with no spaces: "4h55m·5h57m", "+160m·3cat", the dots in `hide`.  (Not a comma, which is in the
  ## numbers themselves.)
  for k, p in parts:
    if k > 0:
      result.add Span(text: dot, styles: @[styleName("hide")])
    result.add p
