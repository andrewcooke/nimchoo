## Styled text written as markup, the way all output is written: `~"<good imported> {n} files <hide ({t:.1f}s)>"`.  A
## `<` opens a style, named by the word after it and ended by one space; the matching `>` closes it.  (Angle brackets,
## as they are rare in the program's text; `[` is in every synopsis.)  Text between backticks is literal text: `` `nch
## climbs` `` is exactly `<code nch climbs>`.  Styles nest, and what text in several looks like is the theme's to say
## (`core/theme.nim`).  A number from 0 to 1 is a style too, drawn from a scale of the theme (`<fitness <0.37 ...>>`);
## two at once are refused.  A backslash before `<`, `>`, a backtick or a backslash is that character.  A line written
## back as markup is `line.markupOf` (what `nch --no-style` shows).
##
## A style with nothing in it (`<em >`, or `<em>`) is an empty span in it.  `<fill>` is a space where a
## view that fills its window may add more (`line.fillStyle`): `<hide 1–40 of 112><fill><hide ? keys>`.
##
## A style may run over a newline: the text is read into lines (`style.Line`), and each span carries its styles, so a
## line is drawn on its own (it starts from nothing and ends with a reset), and can be cut or printed without the next.
##
## Reading the markup needs no theme, and every style name is checked against `programStyles` when the program is
## compiled (a name no theme defines changes nothing when drawn).

import std/[macros, options, sequtils, strformat, strutils, sugar]
import ./[errors, line, theme]

{.push raises: [].}

const
  holeStart = '\x01' ## (where a value goes, while the markup around it is read)
  holeEnd = '\x02'

func style*(s: StyleName): StyleName =
  ## A style given as a value (`~"<{s} ...>"`) is that style; anything else with a `style` function (a log event,
  ## `vocabulary.style`) can be given too.
  s

func parseMarkup*(text: string): seq[Line] {.raises: [MarkupError].} =
  ## The lines of `text`.
  result = @[newSeq[Span]()]
  var open: seq[tuple[name: string, at: int, tick: bool, before: (int, int)]]
    # (tick: opened by a backtick, which closes it; before: how many lines and spans there were when it was opened)
  var buffer = ""
  template flush() =
    if buffer.len > 0:
      var names: seq[StyleName]
      for o in open:
        names.add anyStyle(o.name)
      result[^1].add Span(text: buffer, styles: names)
      buffer = ""

  var i = 0
  while i < text.len:
    case text[i]
    of '\\':
      if i + 1 < text.len and text[i + 1] in markupEscaped:
        buffer.add text[i + 1]
        i += 2
      else:
        raiseMarkup(
          "a backslash goes only before <, >, ` or \\ (write \\\\ for a backslash)",
          i + 1,
        )
    of '`':
      flush()
      if open.len > 0 and open[^1].tick:
        discard open.pop()
      else:
        open.add (codeStyle, i + 1, true, (result.len, result[^1].len))
      inc i
    of '<':
      var j = i + 1
      if j < text.len and text[j] == holeStart:
        # a style given as a value (`<{e} ...>`): the macro puts it in
        j = text.find(holeEnd, j) + 1
      else:
        while j < text.len and text[j] in {'a' .. 'z', '0' .. '9', '-', '.'}:
          inc j
      let name = text[i + 1 ..< j]
      if not isStyleName(name) and not name.startsWith(holeStart):
        raiseMarkup(
          "a < starts a style, so the name of one follows it (write \\< for a <)", i + 1
        )
      if j >= text.len or text[j] notin {' ', '>'}:
        raiseMarkup(
          fmt"the name of a style is followed by a space: <{name} text>", j + 1
        )
      if name.numberOf.isSome and open.anyIt(it.name.numberOf.isSome):
        raiseMarkup("a number inside another: a scale draws one at a time", i + 1)
      flush()
      if text[j] == '>': # (`<em>`: as `<em >`)
        result[^1].add Span(
          text: emptyText(name), styles: open.mapIt(anyStyle(it.name)) & anyStyle(name)
        )
      else:
        open.add (name, i + 1, false, (result.len, result[^1].len))
      i = j + 1
    of '>':
      if open.len == 0:
        raiseMarkup("this > closes no style (write \\> for a >)", i + 1)
      if open[^1].tick:
        raiseMarkup(
          "a > inside literal text (write \\> for a >, or close the backtick first)",
          i + 1,
        )
      flush()
      if open[^1].before == (result.len, result[^1].len):
        # nothing in it: an empty span in its styles (a blank line that keeps them)
        result[^1].add Span(
          text: emptyText(open[^1].name), styles: open.mapIt(anyStyle(it.name))
        )
      discard open.pop()
      inc i
    of '\n':
      flush()
      result.add newSeq[Span]()
      inc i
    else:
      buffer.add text[i]
      inc i
  if open.len > 0:
    if open[^1].tick:
      raiseMarkup("a backtick is not closed (write \\` for a backtick)", open[^1].at)
    raiseMarkup(fmt"<{open[^1].name} is not closed", open[^1].at)
  flush()

func holes(
    text: string
): tuple[markup: string, exprs: seq[string]] {.raises: [MarkupError].} =
  ## `text` with each `{...}` replaced by a mark that the markup leaves alone, and what was in them; `{{` and `}}` are
  ## braces, as in `fmt`.
  var i = 0
  while i < text.len:
    let c = text[i]
    if c == '{' and i + 1 < text.len and text[i + 1] == '{':
      result.markup.add '{'
      i += 2
    elif c == '}' and i + 1 < text.len and text[i + 1] == '}':
      result.markup.add '}'
      i += 2
    elif c == '{':
      let close = text.find('}', i + 1)
      if close < 0:
        raiseMarkup("a { is not closed (write {{ for a brace)", i + 1)
      result.markup.add holeStart & $result.exprs.len & holeEnd
      result.exprs.add text[i + 1 ..< close]
      i = close + 1
    elif c == '}':
      raiseMarkup("this } closes nothing (write }} for a brace)", i + 1)
    elif c in {holeStart, holeEnd}:
      raiseMarkup("a control character in the text", i + 1)
    else:
      result.markup.add c
      inc i

macro `~`*(literal: string{lit}): Line =
  ## A line written as markup, with values as `fmt` puts them (`~"<good imported> {n} files <hide ({t:.1f}s)>"`).  The
  ## markup is read when the program is compiled: a bracket or a backtick not closed, or a style the program does not
  ## use (`programStyles`), is a compile error.  A style can also be a value, `<{e} ...>`: whatever has a `style`
  ## function, checked when compiled (a log event, whose style the vocabulary says: `~"<{leImported} imported {n}>"`; a
  ## `StyleName`).  A value is text, whatever it holds: no markup is read in it (an activity called `<bad>` or with a
  ## backtick in its name is not markup).  One line: a newline is an error (one `~` per line).
  let text = literal.strVal
  var lines: seq[Line]
  var exprs: seq[string]
  try:
    let h = holes(text)
    exprs = h.exprs
    lines = parseMarkup(h.markup)
  except MarkupError as e:
    error("~: " & e.msg, literal)
  if lines.len != 1:
    error("~: one line only (a newline is not allowed)", literal)
  let spans = nnkBracket.newTree() # (each span, when no value is held)
  let pieces = nnkBracket.newTree() # (each span's spans)
  var anyHeld = false
  for sp in lines[0]:
    var names = nnkBracket.newTree()
    for s in sp.styles:
      if ($s).startsWith(holeStart):
        let k = parseInt(($s)[1 ..^ 2])
        var e: NimNode
        try:
          e = parseExpr(exprs[k])
        except ValueError:
          error("~: cannot read the style {" & exprs[k] & "}", literal)
        names.add newCall(ident"style", e)
        continue
      if $s notin programStyles and $s notin layoutStyles:
        error(
          "~: there is no style '" & $s & "' (the program uses " &
            programStyles.join(", ") & ")",
          literal,
        )
      names.add newCall(bindSym"anyStyle", newLit($s))
    # the text: literal pieces and the values (as `fmt` puts them; a `Amount` with its units in `unit`: `heldSpans`),
    # joined; no markup is read in a value
    let styles = prefix(names, "@")
    var parts = nnkBracket.newTree()
    var piece = ""
    var held = false
    var i = 0
    let t = sp.text
    template literal(text: string) =
      parts.add newCall(
        bindSym"@",
        nnkBracket.newTree(
          nnkObjConstr.newTree(
            bindSym"Span",
            nnkExprColonExpr.newTree(ident"text", newLit(text)),
            nnkExprColonExpr.newTree(ident"styles", styles),
          )
        ),
      )

    while i < t.len:
      if t[i] == holeStart:
        let close = t.find(holeEnd, i)
        if piece.len > 0:
          literal(piece)
          piece = ""
        let k = parseInt(t[i + 1 ..< close])
        if ':' in exprs[k]: # (a format: text)
          parts.add newCall(
            bindSym"heldSpans",
            newCall(bindSym"fmt", newLit("{" & exprs[k] & "}")),
            styles,
          )
        else:
          var e: NimNode
          try:
            e = parseExpr(exprs[k])
          except ValueError:
            error("~: cannot read the value {" & exprs[k] & "}", literal)
          parts.add newCall(bindSym"heldSpans", e, styles)
        held = true
        i = close + 1
      else:
        piece.add t[i]
        inc i
    if not held:
      spans.add nnkObjConstr.newTree(
        bindSym"Span",
        nnkExprColonExpr.newTree(ident"text", newLit(piece)),
        nnkExprColonExpr.newTree(ident"styles", styles),
      )
      pieces.add newCall(bindSym"@", nnkBracket.newTree(spans[^1]))
      continue
    anyHeld = true
    if piece.len > 0:
      literal(piece)
    pieces.add newCall(bindSym"joinedSpans", parts, styles)
  if anyHeld:
    result = newCall(bindSym"spansJoined", pieces)
  else:
    result = newCall(bindSym"@", spans)
  if spans.len == 0 and not anyHeld:
    result = quote:
      newSeq[Span]()

macro `~~`*(literal: string{lit}): seq[Line] =
  let text = literal.strVal
  let items = collect(newSeq):
    # """ used across lines leaves spaces at the end
    for line in text
        .strip(leading = true, chars = Newlines)
        .strip(leading = false)
        .dedent()
        .splitLines():
      newCall(ident("~"), newLit(line))
  result = prefix(newNimNode(nnkBracket).add(items), "@")
