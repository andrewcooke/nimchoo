## A command's modes: the lines of its synopsis, read as the declaration of what may be given together.  Each mode is a
## line (`--edit NAME (--rename NEW | --auto)`): options, the positional, named pieces (`CRITERIA`, a line of its own,
## written once), `[...]` (optional: nothing, or one alternative) and `(...)` (exactly one alternative), with `|`
## between alternatives, nesting meaning "goes with".  A required part is never empty.
##
## The lines are read against the options' descriptions (`grammarOf`: a name or a placeholder that is not the option's
## is a bug, and so a `Defect`) into **forms**: each `|` makes one alternative a form of its own, so a form is only the
## options allowed, the sets of which at least one is needed, the sets of which at most one may be given, and how many
## positionals.  One search (`additions`: how many options must be added for what is typed to fit a form) says what fits
## (`match`), what can still fit (`stillOpen`, for completion), whether two modes overlap (`overlaps`, for a test), and
## what to say when nothing fits (the messages, made here, so the same in every command).  In `core` because completion
## (`core/complete`) needs it as much as the parser does.  Pure.

import std/[options, sequtils, strutils]
import ./[line, markup, optdoc]

{.push raises: [].}

type
  OptId = range[0 .. 255] ## an option: its index in the descriptions
  OptSet = set[OptId]

  Need = object ## at least one of these options
    options: OptSet
    words: Line
      ## how a message says it: `--edit NAME`, "criteria", "one of `--rename NEW`, `--auto`"
    scopes: seq[(OptSet, Line)]
      ## the pieces it is in, the outermost first: each piece's options and words (a message says the outermost that has
      ## nothing given: "criteria" for `--select`, but "a filter" for `-n 5 --invert`, `-n` being a criterion)

  Form = object
    allowed: OptSet
    needs: seq[Need]
    picked: seq[OptSet]
      ## the choices of single options (`--delete | --retire`) that this form takes one of
    atMost: seq[OptSet] ## at most one of each
    least, most: int ## positionals (`most`: high(int) for any number)

  CompiledMode = object
    forms: seq[Form]
    key: OptSet
      ## what every form requires (`--edit`); empty for a mode that requires no one option
    choices: seq[OptSet]
      ## the choices every form requires one of (`--delete | --retire`): in a mode with no `key`, the one typed is its
      ## key
    hidden: bool

  Grammar* = object ## a command's modes, read against its options
    docs: seq[OptDoc]
    written: seq[string]
      ## each option as the lines write it (`--edit NAME`), "" if never written
    free: OptSet ## the options in every mode, unwritten (`-h`, `-y`)
    positional: string ## its name in lower case, for messages ("subject")
    modes: seq[CompiledMode]

  Typed* = object ## what was given, for matching
    options*: seq[(int, string)]
      ## each option once, by index in the descriptions, and as it was typed, in order
    positionals*: int

  MatchKind* = enum
    mkFits
    mkProblem

  Match* = object
    case kind*: MatchKind
    of mkFits:
      mode*: int ## the index of the mode
    of mkProblem:
      why*: Line

  TermKind = enum
    tkOption
    tkName ## a piece, or the positional
    tkOptional
    tkRequired

  Term = object
    case kind: TermKind
    of tkOption:
      id: OptId
    of tkName:
      name: string
      many: bool ## `NAME...`
    of tkOptional, tkRequired:
      alts: seq[seq[Term]]

const many = high(int)

# reading a line

func tokens(text: string): seq[string] =
  ## The words, with the brackets as words of their own (`[--frame` is `[` and `--frame`).
  for w in text.splitWhitespace:
    var s = w
    while s.len > 0 and s[0] in {'[', '('}:
      result.add $s[0]
      s = s[1 .. ^1]
    var closing: seq[string]
    while s.len > 0 and s[^1] in {']', ')'}:
      closing.insert($s[^1], 0)
      s = s[0 ..< s.high]
    if s.len > 0:
      result.add s
    result.add closing

func lineWords*(text: string): seq[string] =
  ## The options and names of a mode's or a piece's line, in the order written, without the brackets and bars (`NAME...`
  ## as `NAME`): what the usage needs of a line (which pieces it names, where it writes an option), read by the same
  ## tokens as the modes are.
  for w in tokens(text):
    if w notin ["[", "]", "(", ")", "|"]:
      result.add(
        if w.endsWith("..."):
          w[0 ..< w.len - 3]
        else:
          w
      )

func isOptionWord(w: string): bool =
  ## Whether the word is an option, not a value: it starts with `-`, and is not a negative number (a position in the
  ## south, `-33.42,-70.63`), as no option starts with a digit.
  w.len > 1 and w[0] == '-' and w[1] notin {'0' .. '9', '.'}

func findOption(docs: seq[OptDoc], name: string): int =
  for k, d in docs:
    if name in d.names:
      return k
  -1

type Reader = object
  words: seq[string]
  at: int
  text: string

func fail(r: Reader, why: string) =
  raiseAssert "mode line '" & r.text & "': " & why

func peek(r: Reader): string =
  if r.at < r.words.len:
    r.words[r.at]
  else:
    ""

func readSeq(r: var Reader, docs: seq[OptDoc], written: var seq[string]): seq[Term]

func readAlts(
    r: var Reader, docs: seq[OptDoc], written: var seq[string], close: string
): seq[seq[Term]] =
  while true:
    result.add r.readSeq(docs, written)
    let w = r.peek
    if w == "|":
      inc r.at
    elif w == close:
      inc r.at
      return
    else:
      r.fail("expected " & close)

func readSeq(r: var Reader, docs: seq[OptDoc], written: var seq[string]): seq[Term] =
  while r.at < r.words.len:
    let w = r.words[r.at]
    case w
    of "|", "]", ")":
      return
    of "[":
      inc r.at
      result.add Term(kind: tkOptional, alts: r.readAlts(docs, written, "]"))
    of "(":
      inc r.at
      result.add Term(kind: tkRequired, alts: r.readAlts(docs, written, ")"))
    else:
      inc r.at
      if w.isOptionWord:
        let k = docs.findOption(w)
        if k < 0:
          r.fail("no option " & w)
        let d = docs[k]
        if d.arity != aFlag and d.metavar.isNone:
          r.fail(w & " has no placeholder for its value")
        let shown = w & d.valueText
        case d.arity
        of aFlag:
          discard
        of aOne, aList:
          if r.peek != d.metavar.get:
            r.fail(w & " is written so: " & shown)
          inc r.at
        of aPair:
          let two = d.metavar.get.split(' ')
          if two.len != 2 or r.words[r.at ..< min(r.at + 2, r.words.len)] != two:
            r.fail(w & " is written so: " & shown)
          r.at += 2
        of aOptional, aListOrNone:
          if r.words[r.at ..< min(r.at + 3, r.words.len)] != @["[", d.metavar.get, "]"]:
            r.fail(w & " is written so: " & shown)
          r.at += 3
        if written[k].len == 0:
          written[k] = shown
        result.add Term(kind: tkOption, id: k)
      elif w.endsWith("..."):
        result.add Term(kind: tkName, name: w[0 ..< w.len - 3], many: true)
      else:
        result.add Term(kind: tkName, name: w)

func readLine(
    text: string, docs: seq[OptDoc], written: var seq[string], alternatives: bool
): seq[Term] =
  ## A line; a piece's may be alternatives (`--first N | --last N`), which are then one required part.
  var r = Reader(words: tokens(text), text: text)
  var alts = @[r.readSeq(docs, written)]
  while alternatives and r.peek == "|":
    inc r.at
    alts.add r.readSeq(docs, written)
  if r.at < r.words.len:
    r.fail("unexpected " & r.words[r.at])
  if alts.len > 1:
    @[Term(kind: tkRequired, alts: alts)]
  else:
    alts[0]

# forms

func join(a, b: Form): Form =
  Form(
    allowed: a.allowed + b.allowed,
    needs: a.needs & b.needs,
    atMost: a.atMost & b.atMost,
    picked: a.picked & b.picked,
    least: a.least + b.least,
    most: (if a.most == many or b.most == many: many
    else: a.most + b.most),
  )

func product(a, b: seq[Form]): seq[Form] =
  for x in a:
    for y in b:
      result.add join(x, y)

func listed(g: Grammar, s: OptSet): Line =
  ## "`--rename NEW`, `--auto` or `--retire`"
  var names: seq[string]
  for o in s:
    names.add g.written[o]
  for k, n in names:
    if k > 0:
      result.add plain(if k == names.high: " or " else: ", ")
    result.add ~"`{n}`"

func oneOf(g: Grammar, s: OptSet): Line =
  if s.card == 1:
    g.listed(s)
  else:
    ~"one of " & g.listed(s)

type Pieces = seq[(Piece, seq[Term])]

func expand(g: Grammar, terms: seq[Term], pieces: Pieces, top: bool): seq[Form]

func nonEmpty(f: Form, words: Line): Form =
  ## The form, needing at least one of its options if nothing in it is needed yet.
  result = f
  if f.needs.len == 0:
    result.needs.add Need(options: f.allowed, words: words)

func wholeNeed(f: Form): bool =
  ## Whether all that the form needs is one of its options: then, optional, it is just the options allowed.
  f.needs.allIt(it.options == f.allowed) and f.least == 0 and f.most == 0

func expandAlts(
    g: Grammar, alts: seq[seq[Term]], pieces: Pieces, top = false
): seq[seq[Form]] =
  ## (`top`: the positional may be inside, `[SUBJECT]`)
  for a in alts:
    result.add g.expand(a, pieces, top)

func expandTerm(g: Grammar, t: Term, pieces: Pieces, top: bool): seq[Form] =
  case t.kind
  of tkOption:
    result = @[
      Form(
        allowed: {OptId(t.id)},
        needs: @[Need(options: {OptId(t.id)}, words: g.listed({OptId(t.id)}))],
      )
    ]
  of tkName:
    for (p, terms) in pieces:
      if p.name == t.name:
        doAssert not t.many, "a piece is not written with ...: " & t.name
        result = g.expand(terms, pieces, false).mapIt(it.nonEmpty(p.words))
        var all: OptSet
        for f in result:
          all = all + f.allowed
        for f in result.mitems:
          for n in f.needs.mitems:
            n.scopes.insert((all, p.words), 0)
        return
    doAssert top and g.positional.len > 0 and t.name.toLowerAscii == g.positional,
      "not a piece nor the positional, or the positional not at the top of a line: " &
        t.name
    result = @[Form(least: 1, most: (if t.many: many else: 1))]
  of tkRequired:
    let alts = g.expandAlts(t.alts, pieces)
    var choice: OptSet # (alternatives that are each one option: a choice)
    if alts.allIt(it.len == 1 and it[0].allowed.card == 1 and it[0].wholeNeed):
      for forms in alts:
        choice = choice + forms[0].allowed
    for forms in alts:
      for f in forms:
        var made = f.nonEmpty(g.oneOf(f.allowed))
        if choice.card > 0:
          made.picked.add choice
        result.add made
  of tkOptional:
    let alts = g.expandAlts(t.alts, pieces, top)
    if alts.allIt(it.len == 1 and it[0].wholeNeed):
      # `[--a]`, `[PLACE]`, `[--a | --b]`: the options allowed, at most one alternative
      var f = Form()
      var sets: seq[OptSet]
      for forms in alts:
        f.allowed = f.allowed + forms[0].allowed
        sets.add forms[0].allowed
      if sets.len > 1:
        for k in 0 ..< sets.len:
          for j in k + 1 ..< sets.len:
            for a in sets[k]:
              for b in sets[j]:
                f.atMost.add {a, b}
      return @[f]
    if alts.len == 1 and alts[0].len == 1 and alts[0][0].needs.len == 0:
      # `[SUBJECT]`: none or one
      var f = alts[0][0]
      f.least = 0
      return @[f]
    result.add Form()
    for forms in alts:
      result.add forms

func expand(g: Grammar, terms: seq[Term], pieces: Pieces, top: bool): seq[Form] =
  result = @[Form()]
  for t in terms:
    result = product(result, g.expandTerm(t, pieces, top))

func keyOf(forms: seq[Form]): OptSet =
  ## The options that every form requires.
  for k, f in forms:
    var mine: OptSet
    for n in f.needs:
      if n.options.card == 1:
        mine = mine + n.options
    result =
      if k == 0:
        mine
      else:
        result * mine

func choicesOf(forms: seq[Form]): seq[OptSet] =
  ## The choices of single options that every form takes one of.
  if forms.len == 0:
    return
  for c in forms[0].picked:
    if c notin result and forms.allIt(c in it.picked):
      result.add c

func keyGiven(m: CompiledMode, given: OptSet): Option[OptSet] =
  ## The mode's key as given, if it is: what every form requires (`--edit`), or, for a mode that requires no one option,
  ## the option typed of each of its choices (`--retire`); none for a mode that has neither.
  if m.key.card > 0:
    return (if m.key <= given: some(m.key) else: none(OptSet))
  if m.choices.len == 0:
    return none(OptSet)
  var key: OptSet
  for c in m.choices:
    let typed = c * given
    if typed.card == 0:
      return none(OptSet)
    key = key + typed
  some(key)

func keyless(m: CompiledMode): bool =
  ## Whether the mode needs no option of its own.
  m.key.card == 0 and m.choices.len == 0

func grammarOf*(
    docs: seq[OptDoc], positional: string, modes: seq[Mode], pieces: seq[Piece] = @[]
): Grammar =
  ## The modes of a command, read against its options (`positional`: the positional's name as the lines write it, "" if
  ## it takes none).  A line that names something that is not there is a bug: a `Defect`.
  doAssert docs.len <= 256, "too many options"
  result = Grammar(
    docs: docs, written: newSeq[string](docs.len), positional: positional.toLowerAscii
  )
  for k, d in docs:
    if "-h" in d.names or "-y" in d.names:
      result.free.incl OptId(k)
  var read: Pieces
  for p in pieces:
    read.add (p, readLine(p.line, docs, result.written, true))
  var lines: seq[seq[Term]]
  for m in modes:
    lines.add readLine(m.line, docs, result.written, false)
  # (every line read before any is expanded: the words of a need are the option as first written)
  for k, m in modes:
    let terms = lines[k]
    let forms = result.expand(terms, read, true).deduplicate
    result.modes.add CompiledMode(
      forms: forms, key: keyOf(forms), choices: choicesOf(forms), hidden: m.hidden
    )

func grammarOf*(args: ArgsDoc): Grammar =
  ## The modes a command declares, read against its options.
  grammarOf(args.options, args.positional.name, args.modes, args.pieces)

# the search

func breaks(f: Form, s: OptSet): bool =
  for m in f.atMost:
    if (s * m).card > 1:
      return true
  false

func search(f: Form, have: OptSet, depth: int): int =
  ## The fewest options to add to `have` for every need of the form to be met, -1 if none will do.
  var unmet = -1
  for k, n in f.needs:
    if (n.options * have).card == 0:
      unmet = k
      break
  if unmet < 0:
    return 0
  if depth > f.needs.len:
    return -1
  result = -1
  for o in f.needs[unmet].options * f.allowed:
    let next = have + {o}
    if f.breaks(next):
      continue
    let r = f.search(next, depth + 1)
    if r >= 0 and (result < 0 or r + 1 < result):
      result = r + 1

func additions(f: Form, given: OptSet): int =
  ## How many options must be added to what is given for it to fit the form; -1 if adding cannot make it fit.
  if given - f.allowed != {} or f.breaks(given):
    return -1
  f.search(given, 0)

func positionalsFit(f: Form, n: int): bool =
  n >= f.least and n <= f.most

func setOf(t: Typed, free: OptSet): OptSet =
  for (k, _) in t.options:
    if OptId(k) notin free:
      result.incl OptId(k)

func satisfiable(m: CompiledMode, s: OptSet): bool =
  m.forms.anyIt(it.additions(s) >= 0)

# messages

func spelled(g: Grammar, s: OptSet): string =
  ## A key as the lines write it, without the values: "--all --delete".
  var names: seq[string]
  for o in s:
    names.add g.written[o].split(' ')[0]
  names.join(" ")

func article(word: string): string =
  if word.len > 0 and word[0] in {'a', 'e', 'i', 'o', 'u'}: "an " else: "a "

func said(n: Need, have: OptSet): Line =
  ## The need, as a message says it: by the outermost piece it is in that has nothing given, else by its own words.
  for (s, words) in n.scopes:
    if (s * have).card == 0:
      return words
  n.words

func unmetWords(f: Form, have: OptSet, within = none(OptSet)): Line =
  ## What the form still needs, as words ("criteria", "`--file`", joined with "and"); only the needs `within` those
  ## options, if it is given.
  var parts: seq[Line]
  for n in f.needs:
    if within.isSome and not (n.options <= within.get):
      continue
    if (n.options * have).card == 0 and n.said(have) notin parts:
      parts.add n.said(have)
  for k, p in parts:
    if k > 0:
      result.add ~" and "
    result.add p

func goesWith(
    g: Grammar, o: OptId, given: OptSet, among: seq[CompiledMode] = @[]
): Option[Line] =
  ## What the option goes with: the shown modes (and those `among`) that allow it, those that need the fewest added,
  ## each what it lacks: of a mode whose key is not given, only the key ("`--size` goes with `--add NAME`", not with
  ## each way of adding; the next message says what else the mode needs).
  var best = -1
  var found: seq[Line]
  for m in g.modes.filterIt(not it.hidden) & among:
    for f in m.forms:
      if o notin f.allowed:
        continue
      let have = (given * f.allowed) + {o}
      let n = f.additions(have)
      if n <= 0:
        continue
      if best < 0 or n < best:
        best = n
        found = @[]
      if n == best:
        let missing = m.key - have
        let w =
          f.unmetWords(have, (if missing.card > 0: some(m.key)
            else: none(OptSet)))
        if w notin found:
          found.add w
  if found.len == 0:
    return none(Line)
  var l: Line
  for k, w in found:
    if k > 0:
      l.add plain(if k == found.high: " or " else: ", ")
    l.add w
  some(l)

func forPrograms(g: Grammar, o: OptId): Line =
  ## For an option that only hidden modes take.
  for m in g.modes:
    if m.hidden and m.forms.anyIt(o in it.allowed):
      return ~"is for programs (with `{g.spelled(m.key)}`)"
  ~"is not taken here"

func positionalProblem(g: Grammar, m: CompiledMode, who: string, n: int): Option[Line] =
  ## What is wrong with the number of positionals for the mode, if no form takes it.  `who` is the mode's key, "" for a
  ## mode that has none (the message is then after the command's name, which says whose it is).
  if m.forms.anyIt(it.positionalsFit(n)):
    return none(Line)
  let most = m.forms.mapIt(it.most).max
  let least = m.forms.mapIt(it.least).min
  let name = g.positional
  if n > most:
    if who.len == 0:
      if most == 0:
        some(~"no {name} is taken")
      else:
        some(~"one {name} at most")
    elif most == 0:
      some(~"`{who}` takes no {name}")
    else:
      some(~"`{who}` takes at most one {name}")
  else:
    discard least
    if who.len == 0:
      some(~"{article(name)}{name} is needed")
    else:
      some(~"`{who}` needs {article(name)}{name}")

func pairProblem(g: Grammar, m: CompiledMode, t: Typed, given: OptSet): Option[Line] =
  ## In a mode where each option alone may go: the first that cannot go with those before it, and the one it clashes
  ## with.
  var before: OptSet = m.key
  for (k, spelling) in t.options:
    let o = OptId(k)
    if o in g.free or o in m.key:
      continue
    if not m.satisfiable(before + {o}):
      for (j, other) in t.options:
        let p = OptId(j)
        if p == o:
          break
        if p in g.free:
          continue
        if not m.satisfiable(m.key + {p, o}):
          if p in m.key:
            return some(~"`{spelling}` does not go with `{g.spelled(m.key)}`")
          return some(~"`{other}` and `{spelling}` cannot be used together")
      return some(~"`{spelling}` does not go with `{g.spelled(m.key)}`")
    before.incl o
  none(Line)

func missingProblem(
    g: Grammar, modes: seq[CompiledMode], t: Typed, given: OptSet
): Option[Line] =
  ## What is typed can be made to fit by adding: say what, for the first option that needs it.
  for (k, spelling) in t.options:
    let o = OptId(k)
    if o in g.free:
      continue
    if modes.anyIt(it.forms.anyIt(o in it.allowed and it.additions({o}) == 0)):
      continue
    if modes.anyIt(o in it.key):
      continue
    let w = g.goesWith(o, given, modes)
    if w.isSome:
      return some(~"`{spelling}` goes with " & w.get)
  # (only the keys are given: the mode needs more)
  var best = -1
  var parts: seq[Line]
  for m in modes:
    for f in m.forms:
      let n = f.additions(given)
      if n <= 0:
        continue
      if best < 0 or n < best:
        best = n
        parts = @[]
      if n == best:
        let w = f.unmetWords(given)
        if w notin parts:
          parts.add w
  if parts.len == 0:
    return none(Line)
  let key = modes.mapIt(it.key).foldl(a + b)
  var l: Line
  if parts.len > 2:
    l.add ~"one of "
    for k, p in parts:
      if k > 0:
        l.add ~", "
      l.add p
  else:
    for k, p in parts:
      if k > 0:
        l.add ~" or "
      l.add p
  if key.card > 0:
    some(~"`{g.spelled(key)}` needs " & l)
  else:
    some(l & ~" is needed")

func problemIn(
    g: Grammar, modes: seq[CompiledMode], keyed: bool, t: Typed, given: OptSet
): Line =
  ## Why what is typed fits none of these modes (the ones asked for, or with none asked for, those that need no option).
  let who =
    if keyed:
      g.spelled(modes[0].key)
    else:
      ""
  if modes.allIt(not it.forms.anyIt(it.positionalsFit(t.positionals))):
    # (measured against the mode that comes closest: the most taken, or the fewest needed)
    var closest = modes[0]
    for m in modes:
      let (most, least) = (m.forms.mapIt(it.most).max, m.forms.mapIt(it.least).min)
      let (bestMost, bestLeast) =
        (closest.forms.mapIt(it.most).max, closest.forms.mapIt(it.least).min)
      if (t.positionals > most and most > bestMost) or
          (t.positionals < least and least < bestLeast):
        closest = m
    return g.positionalProblem(closest, who, t.positionals).get
  # an option that no form of these modes allows
  for (k, spelling) in t.options:
    let o = OptId(k)
    if o in g.free or modes.anyIt(it.forms.anyIt(o in it.allowed)):
      continue
    if keyed:
      return ~"`{spelling}` does not go with `{who}`"
    let w = g.goesWith(o, given)
    if w.isSome:
      return ~"`{spelling}` goes with " & w.get
    return ~"`{spelling}` " & g.forPrograms(o)
  # options that do not go together
  if not modes.anyIt(it.satisfiable(given)):
    # (in a mode where each option alone may go)
    for m in modes:
      if not t.options.allIt(
        OptId(it[0]) in g.free or m.satisfiable(m.key + {OptId(it[0])})
      ):
        continue
      let p = g.pairProblem(m, t, given)
      if p.isSome:
        return p.get
  # options that a mode takes, with positionals it does not
  let taking = modes.filterIt(it.satisfiable(given))
  if taking.len > 0 and t.options.len > 0:
    let by = (if keyed: who else: t.options[0][1])
    let p = g.positionalProblem(taking[0], by, t.positionals)
    if p.isSome:
      return p.get
  let missing = g.missingProblem(modes, t, given)
  if missing.isSome:
    return missing.get
  ~"these options do not go together"

func match*(g: Grammar, t: Typed): Match =
  ## The mode that what is typed fits, or what is wrong.  No two modes may fit the same (`overlaps`).
  let given = t.setOf(g.free)
  for k, m in g.modes:
    if m.forms.anyIt(it.positionalsFit(t.positionals) and it.additions(given) == 0):
      return Match(kind: mkFits, mode: k)
  # two of one choice (`--retire --unretire`)
  for m in g.modes:
    for c in m.choices:
      var both: seq[OptId]
      for o in c * given:
        both.add o
      if both.len > 1:
        let (x, y) = (g.written[both[0]], g.written[both[1]])
        return Match(kind: mkProblem, why: ~"`{x}` and `{y}` cannot be used together")
  # the modes asked for: their key given (each with the key as typed), and not one whose key another can take as well
  var asked: seq[CompiledMode]
  for m in g.modes:
    let key = m.keyGiven(given)
    if key.isSome:
      var a = m
      a.key = key.get
      asked.add a
  var kept: seq[CompiledMode]
  for k, m in asked:
    var subsumed = false
    for j, other in asked:
      if j != k and not (other.key <= m.key) and other.satisfiable(m.key + other.key):
        subsumed = true
    if not subsumed:
      kept.add m
  if kept.len > 1:
    let a = g.spelled(kept[0].key)
    let b = g.spelled(kept[1].key)
    return Match(kind: mkProblem, why: ~"`{a}` and `{b}` cannot be used together")
  if kept.len == 1:
    return Match(kind: mkProblem, why: g.problemIn(kept, true, t, given))
  let open = g.modes.filterIt(it.keyless and not it.hidden)
  if open.len == 0:
    # (every mode needs an option of its own, and none is given)
    var keys: OptSet
    for m in g.modes:
      if not m.hidden:
        keys = keys + m.key
        for c in m.choices:
          keys = keys + c
    return Match(kind: mkProblem, why: g.oneOf(keys) & ~" is needed")
  Match(kind: mkProblem, why: g.problemIn(open, false, t, given))

func stillOpen*(g: Grammar, t: Typed, o: int): bool =
  ## Whether a shown mode may still be reached with the option `o` added to what is typed (for completion).
  if OptId(o) in g.free:
    return true
  let s = t.setOf(g.free) + {OptId(o)}
  g.modes.anyIt(
    not it.hidden and it.forms.anyIt(it.additions(s) >= 0 and t.positionals <= it.most)
  )

func positionalOpen*(g: Grammar, t: Typed): bool =
  ## Whether one more positional may be typed, in a shown mode still possible.
  let s = t.setOf(g.free)
  g.modes.anyIt(
    not it.hidden and it.forms.anyIt(it.additions(s) >= 0 and t.positionals < it.most)
  )

func overlaps*(g: Grammar): seq[(int, int)] =
  ## The pairs of modes that some command line fits both of (for a test: there must be none).
  for a in 0 ..< g.modes.len:
    for b in a + 1 ..< g.modes.len:
      block pair:
        for fa in g.modes[a].forms:
          for fb in g.modes[b].forms:
            let both = Form(
              allowed: fa.allowed * fb.allowed,
              needs: fa.needs & fb.needs,
              atMost: fa.atMost & fb.atMost,
            )
            let positionals = max(fa.least, fb.least) <= min(fa.most, fb.most)
            if positionals and both.additions({}) >= 0:
              result.add (a, b)
              break pair

func unused*(g: Grammar): seq[string] =
  ## The options (by their first name) that no mode can be given (for a test: there must be none, but `-h` and `-y`).
  for k, d in g.docs:
    let o = OptId(k)
    if o in g.free:
      continue
    if not g.modes.anyIt(it.forms.anyIt(o in it.allowed and it.additions({o}) >= 0)):
      result.add d.names[0]

func allowedIn*(g: Grammar, mode: int): seq[int] =
  ## The options that a mode may be given (by index in the descriptions), in order.
  for k in 0 ..< g.docs.len:
    if g.modes[mode].forms.anyIt(OptId(k) in it.allowed):
      result.add k

func hiddenMode*(g: Grammar): Option[int] =
  ## The mode for programs (the page's worker), if there is one; there is at most one.
  for k, m in g.modes:
    if m.hidden:
      return some(k)
  none(int)

type
  GivenKind* = enum
    gkOption ## an option of the descriptions, with its values
    gkUnknown ## a word that is written as an option but is none of them
    gkPositional ## a word that is not an option, nor an option's value

  Given* = object ## a word of a command line, with the values of an option: what it is
    at*: int
      ## where it is in the words: an option's last value (its name, if it has none or is `--name=value`)
    text*: string
      ## the word (an option's: its name as it was spelt, `--tags` of `--tags=a`)
    case kind*: GivenKind
    of gkOption:
      option*: int ## by index in the descriptions
      values*: seq[string]
        ## none for a flag, an optional value left out or a list given none (a list given twice: each time its own)
      inline*: bool ## `--name=value`
      missing*: bool ## a value is wanted (one, or the two of a pair), and the words end
    of gkUnknown, gkPositional:
      discard

  Read* = object
    ## a command line read, the one way every reader of it reads it (`readWords`)
    given*: seq[Given]
    typed*: Typed ## what was given, for the modes
    rest*: int
      ## with `leading`: the first word that is not an option or its value (the command), the number of words if none

func readWords*(docs: seq[OptDoc], words: seq[string], leading = false): Read =
  ## What each word is: an option and its values (`--name=value` is `--name value`; an option with one value takes the
  ## next word whatever it is, one with two the next two; an optional value or a list takes the words that are not
  ## written as options, up to the next that is), a word that looks like an option but is not one of `docs`, or a
  ## positional.  `leading`: stop at the first positional (the options before the command).  The parser applies this,
  ## the server matches an address with it and completion reads the words done with it, so the three cannot read a line
  ## differently.
  result.rest = words.len
  var i = 0
  while i < words.len:
    let w = words[i]
    if not w.isOptionWord:
      if leading:
        result.rest = i
        return
      result.given.add Given(kind: gkPositional, at: i, text: w)
      inc result.typed.positionals
      inc i
      continue
    let eq = (if w.startsWith("--"): w.find('=') else: -1)
    let name = (if eq > 0: w[0 ..< eq] else: w)
    let k = docs.findOption(name)
    if k < 0:
      result.given.add Given(kind: gkUnknown, at: i, text: name)
      inc i
      continue
    var g = Given(kind: gkOption, at: i, text: name, option: k, inline: eq > 0)
    if eq > 0:
      g.values.add w[eq + 1 .. ^1]
    else:
      case docs[k].arity
      of aFlag:
        discard
      of aOne:
        if i + 1 < words.len:
          inc i
          g.values.add words[i]
        else:
          g.missing = true
      of aPair:
        for _ in 0 .. 1:
          if i + 1 < words.len:
            inc i
            g.values.add words[i]
          else:
            g.missing = true
      of aOptional:
        if i + 1 < words.len and not words[i + 1].isOptionWord:
          inc i
          g.values.add words[i]
      of aList, aListOrNone:
        while i + 1 < words.len and not words[i + 1].isOptionWord:
          inc i
          g.values.add words[i]
    g.at = i
    if not result.typed.options.anyIt(it[0] == k):
      result.typed.options.add (k, name)
    result.given.add g
    inc i
