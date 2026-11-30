## The option list of a command's usage text, made from the descriptions of its options (`OptDoc`), so that it cannot
## differ from what the parser accepts; and the tables a usage shows of what the registry holds (`tableLines`: the subjects
## and frames of `map`).  A command's usage is styled lines (`core/line.nim`): its synopsis (made from its modes and
## pieces, `modeSynopsis`, or written by hand by a command not yet given modes) and introduction, written by hand, then this list, then any closing prose and sections, put together by `usageOf` in one order.  Pure: the room to lay out in is given (`line.Room`).

import std/[options, sequtils, strutils, unicode]
import ../../../core/[line, ruled, wrap]
import ./args
export wrap, line

{.push raises: [].}

const
  indent = 2
  gap = 2
  maxLabel = 24 ## a longer label has its help on the next line
  minHelpWidth = 30

func label(d: OptDoc): string =
  ## The names and the value.
  result = d.names.join(", ")
  if d.metavar.isSome:
    result.add(
      if d.arity == aOptional:
        " [" & d.metavar.get & "]"
      else:
        " " & d.metavar.get
    )

func synopsisLines*(text: string): seq[Line] =
  ## The synopsis of a usage: "usage:" in `em`, and each command line in `code` (the indent before the others is not).
  for l in text.splitLines:
    var lead = l.len - l.strip(trailing = false).len
    if l.startsWith("usage: "):
      lead = "usage: ".len
    if l.strip.len == 0:
      result.add plain(l)
    elif l.startsWith("usage: "):
      result.add ~"<em usage:> `{l[lead .. ^1]}`"
    else:
      result.add ~"{l[0 ..< lead]}`{l[lead .. ^1]}`"

const
  usageWord = "usage: "
  minSummary = 30 ## the narrowest a column of summaries may be beside the lines
  dbAndUser* = "[--db PATH] [--user NAME]"
    ## the options before the command, as the synopsis of a command that reads the database as a user shows them
  dbOnly* = "[--db PATH]" ## those of a command that reads the database but not as a user

func wrappedCode(text: string, columns, indent: int): seq[string] =
  ## A line of a synopsis broken between words to fit `columns`, each piece after the first indented by `indent`.
  var piece = ""
  for w in strutils.splitWhitespace(text):
    let width = (if result.len == 0: 0 else: indent)
    if piece.len > 0 and width + piece.runeLen + 1 + w.runeLen > columns:
      result.add piece
      piece = w
    elif piece.len > 0:
      piece.add " " & w
    else:
      piece = w
  if piece.len > 0:
    result.add piece

func words(line: string): seq[string] =
  ## The words of a mode's or a piece's line: options, values and names, without the brackets and bars.
  strutils.splitWhitespace(
    line.multiReplace(("[", " "), ("]", " "), ("(", " "), (")", " "), ("|", " "))
  )

func named(line: string, pieces: seq[Piece]): seq[int] =
  ## The pieces a line names, in the order it names them.
  for w in strutils.splitWhitespace(
    line.multiReplace(("[", " "), ("]", " "), ("(", " "), (")", " "))
  ):
    for k, p in pieces:
      if w == p.name and k notin result:
        result.add k

func whereLines(modes: seq[Mode], pieces: seq[Piece], room: Room): seq[Line] =
  ## "where:", then what each piece the shown lines name stands for (`NAME is LINE`), in the order they are first named,
  ## a piece named by another after those of the lines; a definition too long is broken between words, under itself.
  var order: seq[int]
  for m in modes:
    if not m.hidden:
      for k in named(m.line, pieces):
        if k notin order:
          order.add k
  var i = 0
  while i < order.len:
    for k in named(pieces[order[i]].line, pieces):
      if k notin order:
        order.add k
    inc i
  let pad = usageWord.len
  var widest = 0
  for k in order:
    widest = max(widest, pieces[k].name.runeLen)
  for n, k in order:
    let lead =
      if n == 0:
        ~"<em where:> "
      else:
        plain(spaces(pad))
    let name = pieces[k].name
    let before = ~"`{name}`{spaces(widest - name.runeLen)} is "
    let at = pad + before.drawnWidth(room)
    for j, part in wrappedCode(pieces[k].line, room.columns - at - 2, 0):
      result.add (if j == 0: lead & before else: plain(spaces(at))) & ~"`{part}`"

func modeSynopsis*(
    command, head: string, modes: seq[Mode], room: Room, pieces: seq[Piece] = @[]
): seq[Line] =
  ## The synopsis made from a command's modes (`core/modes`): "usage:", then a line for each shown mode, `nch COMMAND` and
  ## the line as declared, its summary beside it in a column (under it, for a line too long for the column); the options
  ## before the command (`head`: `dbAndUser`, `dbOnly` or "") on the first line only.  Then, after "where:", what each
  ## piece named stands for (`whereLines`).
  var lines: seq[(string, Line)]
  for m in modes:
    if m.hidden:
      continue
    let prefix =
      if lines.len == 0 and head.len > 0:
        "nch " & head & " " & command
      else:
        "nch " & command
    lines.add ((if m.line.len > 0: prefix & " " & m.line else: prefix), m.summary)
  func shown(text: string): Line =
    ~"`{text}`"

  let pad = usageWord.len
  var widest = 0
  for (text, _) in lines:
    let w = shown(text).drawnWidth(room)
    if pad + w + gap + minSummary <= room.columns:
      widest = max(widest, w)
  let column = pad + widest + gap
  let summaryWidth = max(minSummary, room.columns - column)
  for k, (text, summary) in lines:
    let lead =
      if k == 0:
        ~"<em usage:> "
      else:
        plain(spaces(pad))
    let w = shown(text).drawnWidth(room)
    let help = summary.wrapped(Room(columns: summaryWidth, marked: room.marked))
    if w <= widest and widest > 0:
      for n, h in help:
        if n == 0:
          result.add (lead & shown(text) & plain(spaces(column - pad - w)) & h).stripped
        else:
          result.add plain(spaces(column)) & h
    else:
      for n, piece in wrappedCode(text, room.columns - pad - 2, 4):
        result.add (if n == 0: lead else: plain(spaces(pad + 4))) & shown(piece)
      for h in help:
        result.add plain(spaces(column)) & h
  result.add whereLines(modes, pieces, room)

func stepMark(p: Line): int =
  ## The width of the mark of a step of a numbered list ("3. ", or "   6. " for a step repeated by the one before it), or
  ## 0 if the paragraph is not one.
  let t = p.text
  var i = 0
  while i < t.len and t[i] == ' ':
    inc i
  let digits = i
  while i < t.len and t[i] in {'0' .. '9'}:
    inc i
  if i > digits and i + 1 < t.len and t[i] == '.' and t[i + 1] == ' ':
    i + 2
  else:
    0

func proseLines*(paragraphs: seq[Line], room: Room): seq[Line] =
  ## Paragraphs (each a `~"..."` line) wrapped to the room by words, each word keeping its style, a blank line between two.
  ## A paragraph that starts "1. ", "2. " ... is a step of a numbered list (indented, a step inside the one before): no
  ## blank line between two steps, and a step that is wrapped goes on under its text, not under its number.
  for k, p in paragraphs:
    let mark = stepMark(p)
    if k > 0 and not (mark > 0 and stepMark(paragraphs[k - 1]) > 0):
      result.add plain("")
    if mark == 0:
      result.add p.wrapped(room)
    else:
      for n, l in p.wrapped(
        Room(columns: max(1, room.columns - mark), marked: room.marked)
      ):
        result.add(
          if n == 0:
            l
          else:
            plain(spaces(mark)) & l
        )

func groupsOf*(docs: seq[OptDoc], pieces: seq[Piece]): seq[int] =
  ## The piece each option is listed under (-1: none): the piece whose line writes it; then a run of options of a piece
  ## named inside another (`PLACE` in `CRITERIA`) beside a run of that other is taken into it, so that a piece's options
  ## that are listed together are under one heading, the outermost.
  var inside = newSeq[seq[bool]](pieces.len)
    # inside[a][b]: b is named in a, or in a piece named in a ...
  for a in 0 ..< pieces.len:
    inside[a] = newSeq[bool](pieces.len)
    var todo = named(pieces[a].line, pieces)
    while todo.len > 0:
      let b = todo.pop
      if not inside[a][b]:
        inside[a][b] = true
        todo.add named(pieces[b].line, pieces)
  for d in docs:
    var g = -1
    for k, p in pieces:
      if g < 0 and d.names.anyIt(it in words(p.line)):
        g = k
    result.add g
  var changed = true
  while changed:
    changed = false
    for i in 1 ..< result.len:
      let (a, b) = (result[i - 1], result[i])
      if a >= 0 and b >= 0 and a != b:
        let (src, dst) =
          if inside[a][b]:
            (b, a)
          elif inside[b][a]:
            (a, b)
          else:
            (-1, -1)
        if src >= 0:
          # the whole run of `src` that touches the other
          var j = (if src == b: i else: i - 1)
          let step = (if src == b: 1 else: -1)
          while j >= 0 and j < result.len and result[j] == src:
            result[j] = dst
            j += step
          changed = true

func optionLines*(docs: seq[OptDoc], room: Room, pieces: seq[Piece] = @[]): seq[Line] =
  ## The lines for the options: two spaces, the names and the value (in `code`), the help in a column, wrapped to the room;
  ## the names measured as they are drawn (with backticks where there is no colour), so that the help lines up.  The
  ## options of a piece listed together (`groupsOf`) are under its name, indented two more.
  func shown(d: OptDoc): Line =
    ~"`{label(d)}`"

  let groups = groupsOf(docs, pieces)
  func lead(k: int): int =
    indent + (if groups[k] >= 0: indent else: 0)

  func long(k: int): bool =
    lead(k) - indent + label(docs[k]).runeLen > maxLabel

  var labelWidth = 0 # (with the lead)
  for k, d in docs:
    if not long(k):
      labelWidth = max(labelWidth, lead(k) - indent + shown(d).drawnWidth(room))
  let column = indent + labelWidth + gap
  let helpWidth = max(minHelpWidth, room.columns - column)
  let pad = " ".repeat(column)
  for k, d in docs:
    if groups[k] >= 0 and (k == 0 or groups[k - 1] != groups[k]):
      let name = pieces[groups[k]].name
      result.add ~"{spaces(indent)}`{name}`:"
    let l = label(d)
    let before = " ".repeat(lead(k))
    let help = d.help.wrapped(Room(columns: helpWidth, marked: room.marked))
    if long(k) or d.help.len == 0:
      result.add ~"{before}`{l}`"
      for h in help:
        if h.len > 0:
          result.add ~"{pad}" & h
    else:
      for i, h in help:
        if i == 0:
          let between = " ".repeat(column - lead(k) - shown(d).drawnWidth(room))
          let first: Line = ~"{before}`{l}`{between}" & h
          result.add first.stripped
        else:
          result.add ~"{pad}" & h

func tableLines*(header: seq[string], rows: seq[seq[Line]], room: Room): seq[Line] =
  ## A table for a usage text, indented like the options, with lines between the columns and under the headings
  ## (`core/ruled.nim`).
  ruled(header, rows, room, indent, alternate = false)
    # (a few rows, beside text: no alternate rows)

type Section* = tuple[heading: string, lines: seq[Line]]
  ## a part of a usage after the notes, under its heading ("commands", "kinds"): a table, a list

func assembled(
    synopsis: seq[Line],
    room: Room,
    intro, notes: seq[Line],
    options: seq[OptDoc],
    pieces: seq[Piece],
    sections: seq[Section],
): seq[Line] =
  ## A usage, its parts always in this order, a blank line between each two: the synopsis, the introduction and the
  ## options (`optionLines`, under the headings of the `pieces`), the notes (the prose a list of paragraphs, `proseLines`,
  ## wrapped to the room), then each section under its heading, in `em`, lower case, with a colon ("commands:").
  var parts = @[synopsis]
  if intro.len > 0:
    parts.add proseLines(intro, room)
  if options.len > 0:
    parts.add optionLines(options, room, pieces)
  if notes.len > 0:
    parts.add proseLines(notes, room)
  for s in sections:
    parts.add @[~"<em {s.heading.toLowerAscii}:>"] & s.lines
  for k, p in parts:
    if k > 0:
      result.add plain("")
    result.add p

func usageOf*(
    command, head: string,
    args: ArgsDoc,
    room: Room,
    intro: seq[Line] = @[],
    notes: seq[Line] = @[],
    sections: seq[Section] = @[],
): seq[Line] =
  ## The usage of a command with modes, made from its arguments (`Spec.argsDoc`): the synopsis from its modes and pieces
  ## (`modeSynopsis`, `head` the options before the command), the introduction, the options under the pieces' headings,
  ## the notes and the sections (as `assembled` lays them out).
  assembled(
    modeSynopsis(command, head, args.modes, room, args.pieces),
    room,
    intro,
    notes,
    args.options,
    args.pieces,
    sections,
  )

func usageOf*(
    synopsis: seq[Line],
    room: Room,
    intro: seq[Line] = @[],
    options: seq[OptDoc] = @[],
    notes: seq[Line] = @[],
    sections: seq[Section] = @[],
): seq[Line] =
  ## A usage with a synopsis already made, and no pieces (as `assembled` lays it out).
  assembled(synopsis, room, intro, notes, options, @[], sections)

func usageOf*(
    synopsis: string,
    room: Room,
    intro: seq[Line] = @[],
    options: seq[OptDoc] = @[],
    notes: seq[Line] = @[],
    sections: seq[Section] = @[],
): seq[Line] =
  ## The same, with a synopsis written by hand (`synopsisLines`): for a command not yet given modes.
  usageOf(synopsisLines(synopsis), room, intro, options, notes, sections)
