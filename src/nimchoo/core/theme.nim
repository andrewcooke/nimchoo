## Themes: what each style of text looks like on a terminal, read from a theme file.  The
## theme in force is in `Globals` (chosen by the `themes` package when `nch` starts); an empty one draws everything as the
## terminal's own text.
##
## A theme is a list of **rules**, one per line: a **selector**, then any of `fg=COLOUR`, `bg=COLOUR`,
## `weight=bold|normal|dim`, `underline=yes|no`, `italic=yes|no` and `reverse=yes|no` (foreground and background
## swapped).  What a rule leaves out it does not touch.  Blank lines are ignored, and so are comments: a line starting
## with `#`, and the end of a line from a `#` with a space before it and a space (or nothing) after it.
##
## * A selector is names joined by `+`, in any order: `select+em` is text inside both styles.  The line with no selector
##   (it starts with an attribute) is the **base**, which every piece of text is in.  A name is a lower-case letter, then
##   lower-case letters, digits and hyphens (not `r g b h s v`, the components below); or a number from 0 to 1, a **stop**
##   of a scale (`0`, `fitness+0.5`).  A selector is given once.
## * A colour is `#rrggbb`, `[h,s,v]` (each a calculation, below: `h` wraps, the others are clipped to 0 to 1), one of
##   `mix(A, B, K)` (the colour `K`, a calculation clipped to 0 to 1, of the way from `A` to `B`, as a scale between two
##   stops: in HSV, the hue the shorter way round), the sixteen terminal colours (`red`, `bright-red` ...: they follow the terminal's own
##   palette), `terminal` (the terminal's own text or background colour), or a reference.
## * A **reference** is a selector and a property, `code.fg`, `.weight` (the base's), `(select+em).bg` (a compound in
##   parentheses): what text in those styles is drawn with, worked out when the theme is read from the rules above.
##   A reference whose answer needs a tie broken (below) is an error.  A reference with a number reads a scale (below)
##   as text in those styles is drawn, `(fitness+0.5).bg`, `(0.5).bg` (the scale with no name), in brackets; the scale
##   must be whole above the line.
## * A `#rrggbb` colour has the **components** `r g b h s v`, each from 0 to 1 (`code.fg.s`), and `COLOUR{...}` is a colour
##   worked out from another: `foo.fg{v=v^2,h=h+0.1}`.  Inside the braces the bare words are the colour's own components,
##   assigned left to right, each seeing the ones before; the arithmetic is `^`, then `*` `/`, then `+` `-`, with
##   parentheses and numbers; on assignment `h` wraps (modulo 1: hue is a circle) and the others are clipped to 0 to 1.
## * A colour may be a **scale**, `(SOURCE)` or `(SOURCE){...}`, in a rule whose selector has no number: the scale
##   `SOURCE` (`()` the scale with no name, `(fitness)`), whole above the line, read for the selector, each colour worked
##   out by the braces as `COLOUR{...}` is.  `hrzone bg=(){v=v*0.5}` is the same as writing a stop of `hrzone` for each
##   stop of the scale with no name (`hrzone+0 bg=(0).bg{v=v*0.5}` ...), with the line's other attributes too; so the
##   selector has no stops of its own, and two scales on one line have their stops in the same places.
## * The line `EXIT_ON_ERROR` asks that a problem of the theme end the program, with the problem, rather than be warned
##   of and the built-in theme used in its place (for a theme being written).
## * A **variable** is a line `NAME=VALUE`: a colour (`RED=#e04040`, `DIM=code.fg{v=v/2}`), used where a colour is, its
##   components `RED.h`; or a number, a calculation with no colour of its own (so no bare components), used in a
##   calculation.  Which it is, is what its value starts as.  A name is an upper-case letter, then upper-case letters,
##   digits and underscores (so a variable is never a style, a component or a colour of the palette), given once, above
##   its uses.
##
## **Drawing**: a piece of text is in a stack of styles, the outermost first (`line.Span`).  For each property on its own,
## the rules that give it and whose names are all in the stack are the candidates, and the one with the most names wins.
## If no one rule wins (a **tie**), the outermost style is dropped and the search starts again, so that the inner style
## wins.  Ties are reported
## (`drawn`), and logged once each (`TieLog`).  A number in the stack is drawn from a **scale**: the stops whose other
## names are all in the stack, a candidate with those names and one more (`fitness+0` ... before `0` ...): its colours are
## interpolated in HSV (`between`) between the two stops either side of the number, its other properties the lower
## one's.  A scale has stops at 0 and 1, each giving the same properties, colours `#rrggbb` (checked when read).

import std/[algorithm, math, options, sequtils, sets, strformat, strutils]
from std/unicode import `$`, `==`, Rune, runes
import ./[errors, line]

{.push raises: [].}

type
  ColourKind* = enum
    ckTerminal ## the terminal's own foreground or background
    ckBasic ## one of the sixteen colours of the terminal's palette
    ckRgb ## an exact colour (true colour)

  Colour* = object
    case kind*: ColourKind
    of ckTerminal:
      discard
    of ckBasic:
      index*: range[0 .. 15] ## 0-7 the normal colours, 8-15 the bright ones
    of ckRgb:
      r*, g*, b*: uint8

  Weight* = enum
    wtNormal
    wtBold
    wtDim

  Property* = enum ## what a rule may give
    prFg = "fg"
    prBg = "bg"
    prWeight = "weight"
    prUnderline = "underline"
    prItalic = "italic"
    prReverse = "reverse"

  Style* = object ## what a rule gives: none for a property it leaves to the others
    fg*, bg*: Option[Colour]
    weight*: Option[Weight]
    underline*, italic*, reverse*: Option[bool]

  Look* = object ## how a piece of text is drawn: every property
    fg*, bg*: Colour
    weight*: Weight
    underline*, italic*, reverse*: bool

  Rule* = object ## a line of the theme
    names*: seq[string]
      ## the names of its selector, sorted, without the number; none: the base
    at*: Option[float] ## the number of a stop of a scale
    selector*: string ## as written ("" for the base)
    style*: Style

  Tie* = object ## a property that no one rule gave, and how it was settled
    stack*: string ## the styles, outermost first, joined by +
    property*: Property
    winner*: Option[string]
      ## the selector of the rule that gave it in the end; none: the terminal's own

  TieLog* = ref object
    ## the ties met while a command draws, each once (`nch` logs them when it ends)
    found*: OrderedSet[string]

  ThemeFileKind* = enum ## where the text of a theme was read
    tfProgram = "the program's copy"
      ## no file: there is no cache, or the theme chosen could not be used
    tfCarried = "as the program carries it" ## a built-in theme as unpacked in the cache
    tfEdited = "edited"
      ## a built-in theme as edited in the cache (kept, never overwritten)
    tfOwn = "a theme of your own" ## another file in the cache's themes

  ThemeFile* = object ## where the text of a theme was read (`nch --config`)
    case kind*: ThemeFileKind
    of tfProgram:
      discard
    of tfCarried, tfEdited, tfOwn:
      path*: string

  Variable = object ## a line `NAME=VALUE`: a number or a colour
    name: string
    case isColour: bool
    of true:
      colour: Colour
    of false:
      number: float

  Theme* = object
    rules*: seq[Rule] ## in the order of the file
    variables: seq[Variable] ## in the order of the file
    name*: string
      ## what it is called (the file's name without `.theme`; "" when read from text)
    origin*: string
      ## why it is the one in force (`--theme`, `$NCH_THEME` ...: `nch --config`)
    file*: ThemeFile ## where it was read

const
  componentNames = ["r", "g", "b", "h", "s", "v"]
  basicNames = [
    "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
    "bright-black", "bright-red", "bright-green", "bright-yellow", "bright-blue",
    "bright-magenta", "bright-cyan", "bright-white",
  ]
  terminalLook* = Look(
    fg: Colour(kind: ckTerminal),
    bg: Colour(kind: ckTerminal),
    weight: wtNormal,
    underline: false,
    italic: false,
    reverse: false,
  ) ## the terminal's own look: what the base starts from

func `==`*(a, b: Colour): bool =
  if a.kind != b.kind:
    return false
  case a.kind
  of ckTerminal:
    true
  of ckBasic:
    a.index == b.index
  of ckRgb:
    a.r == b.r and a.g == b.g and a.b == b.b

func numberOf*(name: string): Option[float] =
  ## The number a name is, from 0 to 1 (`0`, `0.37`, `1`): the stop of a scale; none for any other name.
  if name.len == 0 or not name.allCharsInSet({'0' .. '9', '.'}) or name.count('.') > 1 or
      name[0] == '.' or name[^1] == '.':
    return
  try:
    let x = parseFloat(name)
    if x >= 0 and x <= 1:
      return some(x)
  except ValueError:
    discard

func isPlainName(s: string): bool =
  s.len > 0 and s[0] in {'a' .. 'z'} and s.allCharsInSet({'a' .. 'z', '0' .. '9', '-'})

func isStyleName*(s: string): bool =
  ## A name of a style: a lower-case letter, then lower-case letters, digits and hyphens; or a number from 0 to 1.
  s.isPlainName or s.numberOf.isSome

func numberText(x: float): string =
  ## A stop's number as written plainly: `0`, `0.5`, `1`.
  result = $x
  if result.endsWith(".0"):
    result.setLen(result.len - 2)

func rule*(names: openArray[string], style: Style): Rule =
  ## A rule for the plain names given (none: the base).
  Rule(names: names.sorted, selector: names.join("+"), style: style)

func key(names: seq[string], at: Option[float]): string =
  ## What makes two selectors the same: the names in order, then the number.
  result = names.join("+")
  if at.isSome:
    result.add "+" & numberText(at.get)

func given*(theme: Theme, selector: string): Style =
  ## What the rule with exactly `selector` gives ("" the base); nothing if there is none.
  var names: seq[string]
  var at: Option[float]
  for part in selector.split('+'):
    if part.numberOf.isSome:
      at = part.numberOf
    elif part.len > 0:
      names.add part
  let k = key(names.sorted, at)
  for r in theme.rules:
    if key(r.names, r.at) == k:
      return r.style

# ---- colours as numbers

type Rgb = tuple[r, g, b: float] ## each 0 to 1

func toRgb(c: Colour): Rgb =
  (c.r.float / 255, c.g.float / 255, c.b.float / 255)

func toColour(c: Rgb): Colour =
  func byte(x: float): uint8 =
    uint8(clamp(round(x * 255), 0.0, 255.0))

  Colour(kind: ckRgb, r: byte(c.r), g: byte(c.g), b: byte(c.b))

func toHsv(c: Rgb): tuple[h, s, v: float] =
  ## Each 0 to 1 (h a fraction of the circle; 0 for a grey, which has no hue).
  let hi = max([c.r, c.g, c.b])
  let d = hi - min([c.r, c.g, c.b])
  result.v = hi
  result.s = (if hi == 0: 0.0 else: d / hi)
  if d > 0:
    let h =
      if hi == c.r:
        (c.g - c.b) / d
      elif hi == c.g:
        (c.b - c.r) / d + 2
      else:
        (c.r - c.g) / d + 4
    result.h = floorMod(h / 6, 1.0)

func fromHsv(h, s, v: float): Rgb =
  let f = floorMod(h, 1.0) * 6
  let i = int(floor(f)) mod 6
  let x = f - floor(f)
  let (p, q, t) = (v * (1 - s), v * (1 - s * x), v * (1 - s * (1 - x)))
  case i
  of 0:
    (v, t, p)
  of 1:
    (q, v, p)
  of 2:
    (p, v, t)
  of 3:
    (p, q, v)
  of 4:
    (t, p, v)
  else:
    (v, p, q)

func component(c: Rgb, name: string): float =
  case name
  of "r": c.r
  of "g": c.g
  of "b": c.b
  of "h": c.toHsv.h
  of "s": c.toHsv.s
  else: c.toHsv.v

func withComponent(c: Rgb, name: string, x: float): Rgb =
  ## `c` with a component set: `h` wraps round the circle, the others are clipped to 0 to 1.
  result = c
  let y = clamp(x, 0.0, 1.0)
  case name
  of "r":
    result.r = y
  of "g":
    result.g = y
  of "b":
    result.b = y
  else:
    var hsv = c.toHsv
    case name
    of "h":
      hsv.h = floorMod(x, 1.0)
    of "s":
      hsv.s = y
    else:
      hsv.v = y
    result = fromHsv(hsv.h, hsv.s, hsv.v)

func between*(a, b: Colour, k: float): Colour =
  ## The colour `k` (0 to 1) of the way from `a` to `b` (both `#rrggbb`: a bug otherwise), each of h, s and v separately;
  ## h the shorter way round (a grey has no hue, so it takes the other's).
  doAssert a.kind == ckRgb and b.kind == ckRgb
  var (x, y) = (toHsv(a.toRgb), toHsv(b.toRgb))
  if x.s == 0:
    x.h = y.h
  if y.s == 0:
    y.h = x.h
  var dh = y.h - x.h
  if dh > 0.5:
    dh -= 1
  elif dh < -0.5:
    dh += 1
  toColour(fromHsv(x.h + k * dh, x.s + k * (y.s - x.s), x.v + k * (y.v - x.v)))

# ---- looks

func gives*(s: Style, p: Property): bool =
  ## Whether the style gives the property.
  case p
  of prFg: s.fg.isSome
  of prBg: s.bg.isSome
  of prWeight: s.weight.isSome
  of prUnderline: s.underline.isSome
  of prItalic: s.italic.isSome
  of prReverse: s.reverse.isSome

func take(look: var Look, s: Style, p: Property) =
  ## The property `p` of `look` as `s` gives it (if it does).
  case p
  of prFg:
    if s.fg.isSome:
      look.fg = s.fg.get
  of prBg:
    if s.bg.isSome:
      look.bg = s.bg.get
  of prWeight:
    if s.weight.isSome:
      look.weight = s.weight.get
  of prUnderline:
    if s.underline.isSome:
      look.underline = s.underline.get
  of prItalic:
    if s.italic.isSome:
      look.italic = s.italic.get
  of prReverse:
    if s.reverse.isSome:
      look.reverse = s.reverse.get

func over*(look: Look, style: Style): Look =
  ## `look` with what `style` gives.
  result = look
  for p in Property:
    result.take(style, p)

type Scale = object ## the stops with the same names
  names: seq[string]
  selector: string ## the names and `F`, for what is said about it
  stops: seq[tuple[at: float, style: Style]] ## in order

func scalesOf(theme: Theme): seq[Scale] =
  for r in theme.rules:
    if r.at.isSome:
      var found = false
      for s in result.mitems:
        if s.names == r.names:
          s.stops.add (r.at.get, r.style)
          found = true
      if not found:
        result.add Scale(
          names: r.names,
          selector: (r.names & @["F"]).join("+"),
          stops: @[(r.at.get, r.style)],
        )
  for s in result.mitems:
    s.stops.sort(
      proc(a, b: tuple[at: float, style: Style]): int =
        cmp(a.at, b.at)
    )

func at(scale: Scale, k: float): Style =
  ## The scale at `k`: its colours between the two stops either side, the rest the lower one's.
  var i = 0 # the stop at or below k, the next above it
  while i + 2 < scale.stops.len and scale.stops[i + 1].at <= k:
    inc i
  let (lo, hi) = (scale.stops[i], scale.stops[min(i + 1, scale.stops.high)])
  let f = (if hi.at > lo.at: clamp((k - lo.at) / (hi.at - lo.at), 0.0, 1.0)
  else: 0.0)
  result = lo.style
  if lo.style.fg.isSome and hi.style.fg.isSome:
    result.fg = some(between(lo.style.fg.get, hi.style.fg.get, f))
  if lo.style.bg.isSome and hi.style.bg.isSome:
    result.bg = some(between(lo.style.bg.get, hi.style.bg.get, f))

func looked*(theme: Theme, styles: seq[StyleName]): tuple[look: Look, ties: seq[Tie]] =
  ## How text in `styles` (the outermost first) looks, and the ties met on the way (the module's documentation).  Two
  ## numbers in one stack are a bug of the program.
  let full = styles.mapIt($it)
  doAssert full.countIt(it.numberOf.isSome) <= 1,
    "two numbers in one stack of styles: " & full.join("+")
  let scales = scalesOf(theme)
  result.look = terminalLook
  for p in Property:
    var stack = full
    var tied = false
    var winner: Option[string]
    while true:
      let names = stack.filterIt(it.numberOf.isNone)
      let numbers = stack.filterIt(it.numberOf.isSome)
      var best = -1
      var found: seq[tuple[selector: string, style: Style]]
      template consider(count: int, sel: string, st: Style) =
        if count > best:
          best = count
          found = @[(sel, st)]
        elif count == best:
          found.add (sel, st)

      for r in theme.rules:
        if r.at.isNone and r.style.gives(p) and r.names.allIt(it in names):
          consider(r.names.len, r.selector, r.style)
      if numbers.len > 0:
        for s in scales:
          if s.stops[0].style.gives(p) and s.names.allIt(it in names):
            consider(s.names.len + 1, s.selector, s.at(numbers[0].numberOf.get))
      if found.len <= 1:
        if found.len == 1:
          result.look.take(found[0].style, p)
          winner = some(found[0].selector)
        break
      tied = true
      stack.delete(0)
    if tied:
      result.ties.add Tie(stack: full.join("+"), property: p, winner: winner)

func lookOf*(theme: Theme, styles: seq[StyleName]): Look =
  ## How text in `styles` (the outermost first) looks.
  looked(theme, styles).look

func hasScale*(theme: Theme, name: string): bool =
  ## Whether the theme can draw a number inside the style `name`: it has stops for `name`, or for no name.
  theme.rules.anyIt(it.at.isSome and it.names.allIt(it == name))

func `$`*(t: Tie): string =
  ## What is logged: `alt+bad: fg from alt (a tie)`.
  let w =
    if t.winner.isNone:
      "the terminal's own"
    elif t.winner.get.len == 0:
      "the line with no name"
    else:
      t.winner.get
  fmt"{t.stack}: {t.property} from {w} (a tie)"

proc record*(log: TieLog, ties: seq[Tie]) =
  ## Keep the ties met (once each); a nil log keeps nothing.
  if log != nil:
    for t in ties:
      log.found.incl $t

# ---- reading a theme

type Reader = object ## a value being read, with the rules above it
  text: string
  i: int
  line: int
  above: Theme

func fail(r: Reader, msg: string) {.noreturn, raises: [ThemeError].} =
  ## A problem of the value, which is named first unless the problem starts with it.
  if msg.startsWith("'" & r.text & "'"):
    raiseTheme(msg, r.line)
  raiseTheme(fmt"'{r.text}': {msg}", r.line)

func peek(r: Reader, ahead = 0): char =
  (if r.i + ahead < r.text.len: r.text[r.i + ahead] else: '\0')

func skipSpace(r: var Reader) =
  while r.peek in Whitespace:
    inc r.i

func expect(r: var Reader, c: char) {.raises: [ThemeError].} =
  r.skipSpace
  if r.peek != c:
    r.fail(fmt"a {c} was expected at {r.i + 1}")
  inc r.i

func word(r: var Reader): string =
  while r.peek in {'a' .. 'z', '0' .. '9', '-', '.'} and
      not (r.peek == '.' and result.len > 0 and result[0] in {'a' .. 'z'}):
    result.add r.peek
    inc r.i

func known(r: Reader, name: string): bool =
  r.above.rules.anyIt(name in it.names)

func reference(
    r: var Reader, names: seq[string]
): tuple[p: Property, look: Look] {.raises: [ThemeError].} =
  ## After `NAMES.`: the property, and the look of text in those styles (the rules above), which must need no tie broken.
  let word = r.word
  var p: Property
  try:
    p = parseEnum[Property](word)
  except ValueError:
    r.fail(
      fmt"'{word}' is not a property (they are fg, bg, weight, underline, italic, reverse)"
    )
  let sel = (if names.len > 1: "(" & names.join("+") & ")"
  else: names.join("+"))
  let numbers = names.filterIt(it.numberOf.isSome)
  let styles = names.filterIt(it.numberOf.isNone)
  if numbers.len > 1:
    r.fail(fmt"{sel}.{p}: a scale is read at one number")
  for n in styles:
    if not r.known(n):
      r.fail(fmt"{sel}.{p}: there is no style {n} above this line")
  if numbers.len == 1:
    # (read as text in those styles is drawn: from the most specific scale, which must be whole by now)
    let scales = scalesOf(r.above).filterIt(it.names.allIt(it in styles))
    if scales.len == 0:
      r.fail(fmt"{sel}.{p}: there is no scale for it above this line")
    for sc in scales:
      if sc.stops[0].at != 0 or sc.stops[^1].at != 1:
        r.fail(
          fmt"{sel}.{p}: the scale {sc.selector} is not whole above this line (its stops run from 0 to 1)"
        )
  let (look, ties) = looked(r.above, names.mapIt(StyleName(it)))
  for t in ties:
    if t.property == p:
      r.fail(
        fmt"{sel}.{p} needs a tie broken: the rules for those styles give it equally (give a rule {names.join(""+"")})"
      )
  (p, look)

func selectorParen(r: Reader): bool =
  ## Whether the `(` here starts a compound selector of a reference (`(a+b).fg`) rather than an expression.
  let j = r.text.find(')', r.i)
  if j < 0 or j + 1 >= r.text.len or r.text[j + 1] != '.':
    return false
  r.text[r.i + 1 ..< j].split('+').allIt(it.isStyleName)

func referred(r: var Reader): tuple[p: Property, look: Look] {.raises: [ThemeError].} =
  ## A reference starting here: `NAME.P`, `(A+B).P` or `.P`.
  var names: seq[string]
  case r.peek
  of '(':
    inc r.i
    names.add r.word
    while r.peek == '+':
      inc r.i
      names.add r.word
    r.expect(')')
  of '.':
    discard
  else:
    names.add r.word
  r.expect('.')
  r.reference(names)

func colourOf(r: Reader, p: Property, look: Look): Colour {.raises: [ThemeError].} =
  case p
  of prFg:
    look.fg
  of prBg:
    look.bg
  else:
    r.fail(fmt"{p} is not a colour (fg and bg are)")

func componentOf(r: var Reader, c: Colour): float {.raises: [ThemeError].} =
  ## After a colour's reference: `.C`, one of its components.
  r.expect('.')
  let name = r.word
  if name notin componentNames:
    r.fail(fmt"'{name}' is not a component of a colour (r g b h s v)")
  if c.kind != ckRgb:
    r.fail("only a #rrggbb colour has components")
  c.toRgb.component(name)

const largest = 1e100
  ## (a calculation's values are kept below this, so that no step can overflow: a theme's numbers are 0 to 1, and a
  ## few steps of them)

func checked(r: Reader, x: float, what: string): float {.raises: [ThemeError].} =
  if abs(x) > largest:
    r.fail(fmt"{what} is too large")
  x

func number(r: var Reader): float {.raises: [ThemeError].} =
  var text = ""
  while r.peek in {'0' .. '9', '.'}:
    text.add r.peek
    inc r.i
  try:
    r.checked(parseFloat(text), text)
  except ValueError:
    r.fail(fmt"'{text}' is not a number")

func sum(r: var Reader, c: Option[Rgb]): float {.raises: [ThemeError].}

func isVariableName(s: string): bool =
  ## An upper-case letter, then upper-case letters, digits and underscores (not hyphens: `ABC-1` is a subtraction).
  s.len > 0 and s[0] in {'A' .. 'Z'} and s.allCharsInSet({'A' .. 'Z', '0' .. '9', '_'})

func variable(r: var Reader): Variable {.raises: [ThemeError].} =
  ## A variable's name here: the variable, from a line above.
  var name = ""
  while r.peek in {'A' .. 'Z', '0' .. '9', '_'}:
    name.add r.peek
    inc r.i
  let k = r.above.variables.findIt(it.name == name)
  if k < 0:
    r.fail(fmt"there is no variable {name} above this line")
  r.above.variables[k]

func numberVariable(r: var Reader): float {.raises: [ThemeError].} =
  ## A variable that is a number here, or a colour's component (`RED.h`).
  let v = r.variable
  if v.isColour:
    if r.peek != '.':
      r.fail(
        fmt"{v.name} is a colour, not a number (its components are {v.name}.h ...)"
      )
    return r.componentOf(v.colour)
  v.number

func atom(r: var Reader, c: Option[Rgb]): float {.raises: [ThemeError].} =
  r.skipSpace
  case r.peek
  of '0' .. '9':
    r.number
  of '-':
    inc r.i
    -r.atom(c)
  of '(':
    if r.selectorParen:
      let (p, look) = r.referred
      r.componentOf(r.colourOf(p, look))
    else:
      inc r.i
      let x = r.sum(c)
      r.expect(')')
      x
  of '.':
    let (p, look) = r.referred
    r.componentOf(r.colourOf(p, look))
  of 'A' .. 'Z':
    r.numberVariable
  of 'a' .. 'z':
    # (a name with a dot and a property after it is a reference, hyphens and all; else the letters are a component, so
    # that `h-1` is h minus 1, and `h-0.02` h minus 0.02: a dot before a digit is a number's)
    let start = r.i
    let w = r.word
    if r.peek == '.' and r.peek(1) in {'a' .. 'z'}:
      r.i = start
      let (p, look) = r.referred
      r.componentOf(r.colourOf(p, look))
    else:
      r.i = start
      var letters = ""
      while r.peek in {'a' .. 'z'}:
        letters.add r.peek
        inc r.i
      if letters notin componentNames:
        r.fail(
          fmt"'{letters}' is not a component of the colour (r g b h s v); a style's colour is {letters}.fg"
        )
      if c.isNone:
        r.fail(
          fmt"'{letters}': there is no colour here to have components (a style's is NAME.fg.{letters})"
        )
      c.get.component(letters)
  else:
    r.fail(
      fmt"a number, a variable, a component or a reference was expected at {r.i + 1}"
    )

func power(r: var Reader, c: Option[Rgb]): float {.raises: [ThemeError].} =
  let x = r.atom(c)
  r.skipSpace
  if r.peek == '^':
    inc r.i
    let y = r.power(c)
    if x == 0 and y < 0:
      r.fail(fmt"0^{y} is not a number")
    if x < 0 and y != floor(y):
      r.fail(fmt"{x}^{y} is not a number")
    if x != 0 and y * ln(abs(x)) > ln(largest):
      r.fail(fmt"{x}^{y} is too large")
    return pow(x, y)
  x

func product(r: var Reader, c: Option[Rgb]): float {.raises: [ThemeError].} =
  result = r.power(c)
  r.skipSpace
  while r.peek in {'*', '/'}:
    let op = r.peek
    inc r.i
    let y = r.power(c)
    if op == '/' and abs(y) < 1 / largest:
      r.fail(fmt"{result}/{y} is not a number")
    result = r.checked(
      if op == '*':
        result * y
      else:
        result / y,
      fmt"{result}{op}{y}",
    )
    r.skipSpace

func sum(r: var Reader, c: Option[Rgb]): float =
  result = r.product(c)
  r.skipSpace
  while r.peek in {'+', '-'}:
    let op = r.peek
    inc r.i
    let y = r.product(c)
    result =
      r.checked((if op == '+': result + y else: result - y), fmt"{result}{op}{y}")
    r.skipSpace

func braces(r: var Reader, colour: Colour): Colour {.raises: [ThemeError].} =
  ## After a colour, `{C=EXPR,...}`: the colour with its components assigned in turn.
  if colour.kind != ckRgb:
    r.fail("only a #rrggbb colour has components to change")
  var c = colour.toRgb
  inc r.i
  while true:
    r.skipSpace
    let name = r.word
    if name notin componentNames:
      r.fail(fmt"'{name}' is not a component of a colour (r g b h s v)")
    r.expect('=')
    c = c.withComponent(name, r.sum(some(c)))
    r.skipSpace
    case r.peek
    of ',':
      inc r.i
    of '}':
      inc r.i
      break
    else:
      r.fail(fmt"a , or a }} was expected at {r.i + 1}")
  c.toColour

func hsvValue(r: var Reader): Colour {.raises: [ThemeError].} =
  ## `[H,S,V]`, each a calculation (with no colour of its own): `h` wraps, the others are clipped to 0 to 1.
  inc r.i
  var hsv: array[3, float]
  for k in 0 .. 2:
    hsv[k] = r.sum(none(Rgb))
    r.expect(if k < 2: ',' else: ']')
  toColour(
    fromHsv(floorMod(hsv[0], 1.0), clamp(hsv[1], 0.0, 1.0), clamp(hsv[2], 0.0, 1.0))
  )

func colour(r: var Reader): Colour {.raises: [ThemeError].}

func mixValue(r: var Reader): Colour {.raises: [ThemeError].} =
  ## After `mix`, `(A, B, K)`: the colour `K` (a calculation, clipped to 0 to 1) of the way from `A` to `B`, as a scale
  ## between two stops is (`between`: in HSV, the hue the shorter way round).
  r.expect('(')
  r.skipSpace
  let a = r.colour
  r.expect(',')
  r.skipSpace
  let b = r.colour
  r.expect(',')
  let k = r.sum(none(Rgb))
  r.expect(')')
  if a.kind != ckRgb or b.kind != ckRgb:
    r.fail("mix is of two #rrggbb colours (terminal and the sixteen have no hsv)")
  between(a, b, clamp(k, 0.0, 1.0))

func colour(r: var Reader): Colour =
  ## A colour as written: `#rrggbb`, `[h,s,v]`, `mix(A, B, K)`, a variable, a name, `terminal`, or a reference; then any
  ## `{...}`.
  case r.peek
  of '[':
    result = r.hsvValue
  of 'A' .. 'Z':
    let v = r.variable
    if not v.isColour:
      r.fail(fmt"{v.name} is a number, not a colour")
    result = v.colour
  of '#':
    let hex = r.text[r.i ..< min(r.i + 7, r.text.len)]
    if hex.len != 7 or not hex[1 ..^ 1].allCharsInSet(HexDigits):
      r.fail(fmt"'{hex}' is not a colour (#rrggbb)")
    try:
      result = Colour(
        kind: ckRgb,
        r: uint8(parseHexInt(hex[1 .. 2])),
        g: uint8(parseHexInt(hex[3 .. 4])),
        b: uint8(parseHexInt(hex[5 .. 6])),
      )
    except ValueError:
      raiseAssert "six hex digits were checked"
    r.i += 7
  of '(', '.':
    let (p, look) = r.referred
    result = r.colourOf(p, look)
  of '0' .. '9':
    r.fail("a scale is read in brackets: (0.5).bg, (name+0.5).bg")
  of 'a' .. 'z':
    let start = r.i
    let w = r.word
    if r.peek == '.':
      r.i = start
      let (p, look) = r.referred
      result = r.colourOf(p, look)
    elif w == "mix" and r.peek == '(':
      result = r.mixValue
    elif w == "terminal":
      result = Colour(kind: ckTerminal)
    elif w in basicNames:
      result = Colour(kind: ckBasic, index: basicNames.find(w))
    elif r.known(w):
      r.fail(fmt"{w} is a style: its colour is {w}.fg or {w}.bg")
    else:
      r.fail(
        fmt"'{w}' is not a colour (#rrggbb, [h,s,v], terminal, one of {basicNames.join("" "")}, or NAME.fg)"
      )
  else:
    r.fail("this is not a colour (#rrggbb, [h,s,v], terminal, a name, or NAME.fg)")
  while r.peek == '{':
    result = r.braces(result)

func colourValue(r: var Reader): Colour {.raises: [ThemeError].} =
  ## The value of `fg=` or `bg=`: a colour, and nothing after it.
  result = r.colour
  if r.i < r.text.len:
    r.fail(fmt"what follows the colour at {r.i + 1} is not part of it")

func referredOnly(
    r: var Reader, p: set[Property], words: string
): tuple[p: Property, look: Look] {.raises: [ThemeError].} =
  ## A value that is a reference to one of the properties `p` (it was not one of `words`).
  if r.peek notin {'a' .. 'z', '(', '.'} or '.' notin r.text:
    r.fail(fmt"this is {words}, or a reference (NAME.{p.toSeq[0]})")
  result = r.referred
  if result.p notin p:
    r.fail(fmt"{result.p} is not {p.toSeq.mapIt($it).join("" or "")}")
  if r.i < r.text.len:
    r.fail(fmt"what follows at {r.i + 1} is not part of the value")

func weightValue(r: var Reader): Weight {.raises: [ThemeError].} =
  case r.text
  of "normal":
    wtNormal
  of "bold":
    wtBold
  of "dim":
    wtDim
  else:
    r.referredOnly({prWeight}, "bold, normal or dim").look.weight

func yesValue(r: var Reader): bool {.raises: [ThemeError].} =
  case r.text
  of "yes":
    true
  of "no":
    false
  else:
    let (p, look) = r.referredOnly({prUnderline, prItalic, prReverse}, "yes or no")
    case p
    of prItalic: look.italic
    of prReverse: look.reverse
    else: look.underline

func attributeWords(words: seq[string]): seq[string] =
  ## The words of a line joined where a space is inside brackets or braces (`fg=a.fg{v = v^2}` is one).
  var depth = 0
  for w in words:
    if depth > 0:
      result[^1].add " " & w
    else:
      result.add w
    depth += w.count({'(', '{', '['}) - w.count({')', '}', ']'})

func parseStyle(
    words: seq[string], line: int, above: Theme
): Style {.raises: [ThemeError].} =
  ## The attributes after the selector, each `key=value`, none twice.
  for word in attributeWords(words):
    let kv = word.split('=', maxsplit = 1)
    if kv.len != 2 or kv[1].len == 0:
      raiseTheme(
        fmt"'{word}' is not key=value (fg=, bg=, weight=, underline=, italic=, reverse=)",
        line,
      )
    let key = kv[0]
    var r = Reader(text: kv[1], line: line, above: above)
    template once(field: untyped, v: untyped) =
      if result.field.isSome:
        raiseTheme(fmt"{key} is given twice", line)
      result.field = some(v)

    case key
    of "fg":
      once(fg, r.colourValue)
    of "bg":
      once(bg, r.colourValue)
    of "weight":
      once(weight, r.weightValue)
    of "underline":
      once(underline, r.yesValue)
    of "italic":
      once(italic, r.yesValue)
    of "reverse":
      once(reverse, r.yesValue)
    else:
      raiseTheme(
        fmt"'{key}' is not an attribute (they are fg, bg, weight, underline, italic, reverse)",
        line,
      )

func parseSelector(text: string, line: int): Rule {.raises: [ThemeError].} =
  ## The selector at the start of a line.
  result.selector = text
  for part in text.split('+'):
    let n = part.numberOf
    if n.isSome:
      if result.at.isSome:
        raiseTheme(fmt"{text}: a selector has one number at most", line)
      result.at = n
    elif part.isPlainName and part notin componentNames:
      if part in result.names:
        raiseTheme(fmt"{text}: {part} is named twice", line)
      result.names.add part
    else:
      raiseTheme(
        fmt"'{part}' is not a name of a style (a lower-case letter, then lower-case letters, digits and hyphens; not r g b h s v) or a number from 0 to 1",
        line,
      )
  result.names.sort()

func isColourValue(r: Reader): bool {.raises: [ThemeError].} =
  ## Whether a variable's value is a colour (else a number): it starts as only a colour does (`#`, `[`, `mix(`, a name
  ## of the palette, `terminal`), or it is a colour variable or a reference with no component after it.
  var c = r
  case c.peek
  of '#', '[':
    return true
  of 'A' .. 'Z':
    let v = c.variable
    return v.isColour and c.peek != '.'
  of 'a' .. 'z':
    let start = c.i
    let w = c.word
    if (w == "mix" and c.peek == '(') or
        (c.peek != '.' and (w == "terminal" or w in basicNames)):
      return true
    if c.peek != '.':
      return false
    c.i = start
  of '(':
    if not c.selectorParen:
      return false
  of '.':
    discard
  else:
    return false
  discard c.referred
  c.peek != '.'

func variableOf(
    text: string, line: int, above: Theme
): Variable {.raises: [ThemeError].} =
  ## A line `NAME=VALUE`: the variable, a colour or a number, worked out from the lines above.
  let parts = text.split('=', maxsplit = 1)
  let name = parts[0].strip
  if not name.isVariableName:
    raiseTheme(
      fmt"'{name}' is not the name of a variable (an upper-case letter, then upper-case letters, digits and underscores)",
      line,
    )
  if parts.len != 2 or parts[1].strip.len == 0:
    raiseTheme(fmt"'{text}' is not NAME=VALUE", line)
  if above.variables.anyIt(it.name == name):
    raiseTheme(fmt"the variable {name} is given twice", line)
  var r = Reader(text: parts[1].strip, line: line, above: above)
  if r.isColourValue:
    result = Variable(name: name, isColour: true, colour: r.colourValue)
  else:
    result = Variable(name: name, isColour: false, number: r.sum(none(Rgb)))
    r.skipSpace
    if r.i < r.text.len:
      r.fail(fmt"what follows at {r.i + 1} is not part of the value")

func isScaleValue(value: string): bool =
  ## Whether an attribute's value is a scale, `(SOURCE)` or `(SOURCE){...}` (a reference has a property after its
  ## brackets: `(a+b).fg`).
  let close = value.find(')')
  value.startsWith('(') and close > 0 and
    (close == value.high or value[close + 1] == '{') and
    value[1 ..< close].split('+').allIt(it.strip.len == 0 or it.isStyleName)

func scaled(
    target: Rule,
    scales: seq[tuple[p: Property, value: string]],
    line: int,
    above: Theme,
): seq[Rule] {.raises: [ThemeError].} =
  ## The stops of a rule whose colours are scales (`isScaleValue`): one for each stop of their scales, which are whole
  ## above the line and have their stops in the same places, each colour worked out by its braces, with the rule's
  ## other attributes (`target.style`).
  if target.at.isSome:
    raiseTheme(
      fmt"{target.selector}: a colour is a scale only for a selector with no number",
      line,
    )
  var stops: seq[seq[tuple[at: float, colour: Colour]]] # (of each scale)
  for (p, value) in scales:
    let close = value.find(')')
    let inside = value[1 ..< close].strip
    var source: seq[string]
    if inside.len > 0:
      let sel = parseSelector(inside, line)
      if sel.at.isSome:
        raiseTheme(fmt"{p}=({inside}): a scale is named with no number", line)
      source = sel.names
    let shown = (if source.len > 0: source.join("+") else: "with no name")
    let found = scalesOf(above).filterIt(it.names == source)
    if found.len == 0:
      raiseTheme(fmt"{p}=({inside}): there is no scale {shown} above this line", line)
    let scale = found[0]
    if scale.stops[0].at != 0 or scale.stops[^1].at != 1:
      raiseTheme(
        fmt"{p}=({inside}): the scale {shown} is not whole above this line (its stops run from 0 to 1)",
        line,
      )
    if not scale.stops[0].style.gives(p):
      raiseTheme(fmt"{p}=({inside}): the scale {shown} gives no {p}", line)
    let braces = value[close + 1 ..^ 1]
    var colours: seq[tuple[at: float, colour: Colour]]
    for (at, style) in scale.stops:
      var c = (if p == prFg: style.fg.get else: style.bg.get)
      if braces.len > 0:
        var r = Reader(text: braces, line: line, above: above)
        c = r.braces(c)
        if r.i < r.text.len:
          r.fail(fmt"what follows at {r.i + 1} is not part of the value")
      colours.add (at, c)
    if stops.len > 0 and colours.mapIt(it.at) != stops[0].mapIt(it.at):
      raiseTheme(
        fmt"{target.selector}: the scales of one rule have their stops in the same places",
        line,
      )
    stops.add colours
  for k, (at, _) in stops[0]:
    var st = target.style
    for i, (p, _) in scales:
      if p == prFg:
        st.fg = some(stops[i][k].colour)
      else:
        st.bg = some(stops[i][k].colour)
    result.add Rule(
      names: target.names,
      at: some(at),
      selector: (target.names & @[numberText(at)]).join("+"),
      style: st,
    )

func uncommented(line: string): string =
  ## The line without its comment, stripped: a line starting with `#` is all comment, and a `#` after a space with a
  ## space or the end after it starts one (not a colour: `#ff0000` has a digit after it).
  let s = line.strip
  if s.startsWith('#'):
    return ""
  for k in 1 ..< s.len:
    if s[k] == '#' and s[k - 1] in Whitespace and
        (k + 1 == s.len or s[k + 1] in Whitespace):
      return s[0 ..< k].strip
  s

const exitOnError = "EXIT_ON_ERROR"
  ## a line of a theme that asks that a problem of the theme end the program, not fall back to a built-in theme

func exitsOnError*(text: string): bool =
  ## Whether the theme in `text` has the line `EXIT_ON_ERROR` (looked for before it is read, as a problem may come
  ## first).
  text.splitLines.anyIt(it.uncommented == exitOnError)

func parseTheme*(text: string): Theme {.raises: [ThemeError].} =
  ## The theme in `text`, the contents of a theme file.
  var line = 0
  var lineOf: seq[int] # (of each rule)
  var keys: seq[string]
  for raw in text.splitLines:
    inc line
    let s = raw.uncommented
    if s.len == 0 or s == exitOnError:
      continue
    if s[0] in {'A' .. 'Z'} and '=' in s and
        s.split('=', maxsplit = 1)[0].strip.splitWhitespace.len == 1:
      # (`NAME=VALUE`; `Bad fg=red` is a style badly named)
      result.variables.add variableOf(s, line, result)
      continue
    let words = s.splitWhitespace
    var r: Rule
    var attributes = words
    if '=' notin words[0]:
      r = parseSelector(words[0], line)
      attributes = words[1 ..^ 1]
    var scales: seq[tuple[p: Property, value: string]]
    var others: seq[string]
    for w in attributeWords(attributes):
      let kv = w.split('=', maxsplit = 1)
      if kv.len == 2 and kv[0] in ["fg", "bg"] and kv[1].isScaleValue:
        if scales.anyIt($it.p == kv[0]):
          raiseTheme(fmt"{kv[0]} is given twice", line)
        scales.add ((if kv[0] == "fg": prFg else: prBg), kv[1])
      else:
        others.add w
    if scales.len > 0:
      for (p, _) in scales:
        if others.anyIt(it.startsWith($p & "=")):
          raiseTheme(fmt"{p} is given twice", line)
      r.style = parseStyle(others, line, result)
      for made in scaled(r, scales, line, result):
        let k = key(made.names, made.at)
        if k in keys:
          raiseTheme(fmt"{made.selector} is given twice", line)
        keys.add k
        lineOf.add line
        result.rules.add made
      continue
    let k = key(r.names, r.at)
    if k in keys:
      if r.selector.len == 0:
        raiseTheme("the line with no name is given twice", line)
      raiseTheme(fmt"{r.selector} is given twice", line)
    r.style = parseStyle(attributes, line, result)
    keys.add k
    lineOf.add line
    result.rules.add r
  for scale in scalesOf(result):
    template failAt(msg: string, place: float) =
      let k = result.rules.findIt(it.names == scale.names and it.at == some(place))
      raiseTheme(msg, lineOf[k])

    let stops = scale.stops
    let name = (if scale.names.len > 0: scale.names.join("+") & "+"
    else: "")
    if stops[0].at != 0 or stops[^1].at != 1:
      raiseTheme(fmt"the stops of a scale run from {name}0 to {name}1")
    for (at, st) in stops:
      for p in Property:
        if st.gives(p) != stops[0].style.gives(p):
          failAt(
            fmt"{name}{numberText(stops[0].at)} and {name}{numberText(at)}: {p} is given in one and not the other",
            at,
          )
      for (c, p) in [(st.fg, prFg), (st.bg, prBg)]:
        if c.isSome and c.get.kind != ckRgb:
          failAt(fmt"{name}{numberText(at)}: a scale's colours are #rrggbb ({p})", at)

func colourCode(c: Colour, background: bool): string =
  case c.kind
  of ckTerminal:
    ""
  of ckBasic:
    let base =
      if c.index < 8:
        (if background: 40 else: 30)
      else:
        (if background: 100 else: 90)
    $(base + c.index mod 8)
  of ckRgb:
    (if background: "48" else: "38") & fmt";2;{c.r};{c.g};{c.b}"

func terminalCodes*(look: Look): string =
  ## The escape code that starts `look` ("" for the terminal's own look: nothing to start).
  var parts: seq[string]
  case look.weight
  of wtNormal:
    discard
  of wtBold:
    parts.add "1"
  of wtDim:
    parts.add "2"
  if look.italic:
    parts.add "3"
  if look.underline:
    parts.add "4"
  if look.reverse:
    parts.add "7"
  for (c, background) in [(look.fg, false), (look.bg, true)]:
    let code = colourCode(c, background)
    if code.len > 0:
      parts.add code
  if parts.len == 0:
    ""
  else:
    "\e[" & parts.join(";") & "m" # (a code built from its parts)

func asStyle*(look: Look): Style =
  ## A style that gives every attribute of `look` (so that it looks the same whatever it is inside).
  Style(
    fg: some(look.fg),
    bg: some(look.bg),
    weight: some(look.weight),
    underline: some(look.underline),
    italic: some(look.italic),
    reverse: some(look.reverse),
  )

type Drawer = object
  ## Text drawn for a terminal, piece by piece, each piece in a look of its own: a look is started where it begins and
  ## reset where it ends.  A backtick is a character like any other: what is typed is a `code` span of a `Line`
  ## (`~"..."`), never found in a text (a name with a backtick in it is drawn with it).
  text: string ## what is drawn so far
  inForce: string ## the codes of the look being drawn

func draw(d: var Drawer, look: Look, text: string) =
  ## Draw `text` in `look`.
  let want = terminalCodes(look)
  if want != d.inForce:
    if d.inForce.len > 0:
      d.text.add "\e[0m"
    d.text.add want
    d.inForce = want
  d.text.add text

func endLine(d: var Drawer) =
  ## The end of a line: a reset, so that nothing runs on.
  if d.inForce.len > 0:
    d.text.add "\e[0m"
    d.inForce = ""

type Paint* = object
  ## how lines are written: the theme in force, the painting (in colour, plain, or as markup), and where the ties met
  ## are kept
  theme*: Theme
  painting*: Painting
  ties*: TieLog ## nil: they are not kept

func drawn*(d: Drawn, paint: Paint): tuple[text: string, ties: seq[Tie]] =
  ## The drawn line as text for a terminal, and the ties met: in colour, each look started where it begins and reset
  ## where it ends, and a reset at the end, so that nothing runs on to the next line (spans side by side that look the
  ## same share one); as markup, its markup (`markupOf`); plain, its text.  A space that is not to be broken
  ## (`line.noBreak`) is drawn as a space.
  case paint.painting
  of pnPlain:
    return (d.spans.text.replace(noBreak, " "), @[])
  of pnMarkup:
    return (markupOf(d.spans).replace(noBreak, " "), @[])
  of pnColour:
    discard
  var dr: Drawer
  for s in d.spans:
    let (look, ties) = looked(paint.theme, s.styles)
    result.ties.add ties
    dr.draw(look, s.text.replace(noBreak, " "))
  dr.endLine()
  result.text = dr.text

func background*(paint: Paint): string =
  ## What starts the theme's background, so that what the terminal clears after it (in the colour then in force: its
  ## "background colour erase") is in it: the base's look (`terminalCodes`), in colour if the base has a background;
  ## nothing otherwise (the terminal's own background, or no colour).
  if paint.painting != pnColour:
    return ""
  let base = looked(paint.theme, @[]).look
  if base.bg.kind == ckTerminal:
    ""
  else:
    terminalCodes(base)

func toEdge*(paint: Paint): string =
  ## What follows a line written in colour so that the rest of its row is in the theme's background (`background`,
  ## then cleared to the end of the row, then a reset, so that nothing runs on); nothing where it is the terminal's own.
  let start = paint.background
  if start.len == 0:
    ""
  else:
    start & "\e[K\e[0m"

func drawn*(line: Line, paint: Paint): tuple[text: string, ties: seq[Tie]] =
  ## The line as text for a terminal, and the ties met: drawn with its stand-ins (`line.asDrawn`: without colour a `*`
  ## before the selection and literal text between backticks; in colour, literal text in a message keeps its backticks,
  ## so that the message is one colour), then coloured (or written as markup).
  drawn(asDrawn(line, paint.painting.drawing), paint)

func render*(line: Line, paint: Paint): string =
  ## The line as text for a terminal (`drawn`, without the ties).
  drawn(line, paint).text

proc shown*(paint: Paint, line: Line | Drawn): string =
  ## The line as text for a terminal (`drawn`), its ties kept in `paint.ties`.
  let (text, ties) = drawn(line, paint)
  paint.ties.record(ties)
  text
