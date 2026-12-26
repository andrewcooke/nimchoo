## The parser and the builders of options.  What it does, and what every option is spared, is the package's
## documentation (`package.nim`).  `parseModes` is the parser; `parseOptions` is the walk alone, without modes (its
## tests use it).  An option's problem is a sentence that does not name the option: the parser adds `--name is ...`
## where it can (`valueIs`).  A bare number given to an option with a default unit (`withUnit`) is `pkUnit`, with the
## arguments corrected (`core/unitfix.nim` says what a command does about it).  Pure.

import std/[math, options, sequtils, strutils]
import ../../../core/[ask, line, markup, modes, optdoc, unitfix]
import ../ui/units
export optdoc, line, markup, unitfix, ask.YesOrNo

{.push raises: [].}

type
  Problem* = Option[Line]
    ## what is wrong with an option or a command line; none if nothing

  Validator* = proc(value: string): bool {.noSideEffect, nimcall, raises: [].}
    ## What a value may be: true if this one may.

  Check* = object ## what an option's values may be, and how a refusal says it
    ok*: Validator ## nil: anything (the option reads it)
    what*: string
      ## "a day, like 2025-11-03": "`--days` is a day, like 2025-11-03 (not 'x')"

  AddUnit* =
    proc(value, unit: string): Option[string] {.nimcall, noSideEffect, raises: [].}
    ## The value with the default `unit` added where it is missing; none if it needs none.

  WantsUnit* = object ## How an option's value takes a unit.
    unit*: string ## what a bare number is taken to have (`km`)
    add*: AddUnit
      ## how it is added to a value that has none (`plainAddUnit`: after the number; a range, `40..`: `40km..`)

  ParseKind* = enum
    pkOk
    pkHelp
    pkProblem
    pkUnit

  Parsed*[T] = object
    ## What a command line came to: a valid command (`params`), a request for help, or a problem to say.
    yOrN*: YesOrNo ## what `-y` or `--no` says to every question (`core/ask`)
    case kind*: ParseKind
    of pkOk:
      params*: T
    of pkHelp:
      discard
    of pkProblem:
      why*: Line ## what is wrong, as a sentence (`~"..."`)
    of pkUnit:
      fix*: UnitFix
        ## valid once the default unit is added to the numbers that had none: what they were, and the corrected
        ## arguments (`core/unitfix.unitRetry` asks, and runs the command again with them)

  Apply*[P] = proc(p: var P, name, value: string): Problem {.nimcall, raises: [].}
    ## Take an option (`name` is the way it was spelt); `value` is "" for a flag.

  ApplyList*[P] =
    proc(p: var P, name: string, values: seq[string]): Problem {.nimcall, raises: [].}
    ## Take an option that has a list of values (`--tags a b`): the words up to the next option, of every time it is
    ## given; called once, after the other options.  None only for `aListOrNone`.

  ApplyPair*[P] =
    proc(p: var P, name, first, second: string): Problem {.nimcall, raises: [].}
    ## Take an option of two values (`--climb-time farellones₂ ..1h50m`).

  Opt*[P] = object
    names*: seq[string] ## "-h", "--help"
    arity*: Arity
      ## no value, one, one that may be left out (the next word is it unless that is an option: `apply` is then given
      ## "", as `nch --install-completion [SHELL]`), two (`applyPair` is used: `--climb-time CLIMB RANGE`, a bare number
      ## in the second given its unit after asking), or a list (`applyList` is used, not `apply`; each bare number given
      ## its unit likewise): the one fact, which `doc` hands on
    apply*: Apply[P]
    applyList*: ApplyList[P]
    applyPair*: ApplyPair[P]
    metavar*: Option[string]
      ## how the usage shows its value; none: it takes none (a flag)
    help*: Line
    completion*: Completion
    unit*: Option[WantsUnit]
      ## what a bare number is taken to have, if the option wants a unit (`withUnit`).  The command line is then a
      ## `pkUnit` (`UnitFix`), not an error: a person is asked whether that was meant
    valid*: Check
      ## what the value may be (each value of a list): needed by an option of a command's page (its worker's mode)

  Positional*[P] = proc(p: var P, arg: string): Problem {.nimcall, raises: [].}

  Spec*[P] = object
    modes*: seq[Mode]
      ## what may be given together, as the synopsis's lines (`core/modes`): parsed with `parseModes`, one for
      ## each value of the command's enum of modes, indexed by it (every command has at least one)
    pieces*: seq[Piece] ## the named parts of the modes' lines
    opts*: seq[Opt[P]]
    positional*: Positional[P] ## nil: only options are allowed
    positionalDoc*: PositionalDoc
      ## what the shell may offer for a positional (with `positional` only): by default nothing
    noYes*: bool
      ## the spec of the options before the command: `-y` and `--no` are accepted by every command (as `-h`), not there

const
  fine* = none(Line) ## nothing is wrong
  yOrNNames = ["-y", "--yes", "--no"]
    ## accepted by every command (declared here, once): answer every question yes (`--no`: no)

func check*(ok: Validator, what: string): Check =
  ## What an option's values may be (`ok`), and what that is in words (`what`, for "`--x` is WHAT (not 'y')").
  Check(ok: ok, what: what)

func refuse*(why: Line): Problem =
  ## Something is wrong: say what, in a sentence that does not name the option.
  some(why)

func plainAddUnit*(value, unit: string): Option[string] =
  ## The unit after a bare number; none if the value is not one.
  var x: float
  var rest: string
  if unitNumber(value, x, rest) and rest.len == 0:
    some(value & unit)
  else:
    none(string)

func withUnit*[P](o: Opt[P], unit: string, addUnit: AddUnit = plainAddUnit): Opt[P] =
  ## The option reads a bare number as a number of `unit` (and the parse comes out as `pkUnit`, so that the person is
  ## asked).  For a value that is more than a number (a range), `addUnit` says how the unit is added.
  result = o
  result.unit = some(WantsUnit(unit: unit, add: addUnit))

func problemWith*[T](why: Line): Parsed[T] =
  Parsed[T](kind: pkProblem, why: why)

func problem*[T](p: Parsed[T]): string =
  ## What is wrong with the command line as text, "" if nothing is (for a test; a message says `why`).
  if p.kind == pkProblem: p.why.plainText else: ""

func help*[T](p: Parsed[T]): bool =
  ## Whether help was asked for.
  p.kind == pkHelp

func helpAsked[T](): Parsed[T] =
  Parsed[T](kind: pkHelp)

func parsedOk*[T](params: T): Parsed[T] =
  Parsed[T](kind: pkOk, params: params)

type Bare = object ## where a number without its unit was given
  at: int ## the index in the arguments of the value (or of `--name=value`)
  inName: bool ## it was `--name=value`
  fixed: string ## the value with the unit added
  item: Unitless

type Walked = object
  ## What the walk noticed besides the options: numbers with no unit, `-y` or `--no`, and what was given (for the
  ## modes).
  bare: seq[Bare]
  yOrN: YesOrNo
  typed: Typed

func valueIs*(name, what, value: string): Problem =
  ## "--fthr is a whole number of beats per minute, 80 to 230 (not 'x')"
  refuse(~"`{name}` is {what} (not '{value}')")

func refused[P](o: Opt[P], name: string, values: seq[string]): Problem =
  ## What is wrong with the values of an option, whatever the option does with them: an empty one, or one its `valid`
  ## refuses.
  for v in values:
    if v.len == 0:
      # (an empty value is no value: `--search ""`, `--tags=`; it would be read as one, or as none, by each option)
      return refuse(~"`{name}` cannot take an empty value")
    if o.valid.ok != nil and not o.valid.ok(v):
      return valueIs(name, o.valid.what, v)
  fine

proc walk[P](
    args: seq[string],
    spec: Spec[P],
    p: var P,
    leading: bool,
    next: var int,
    seen: var Walked,
): Problem =
  let read = readWords(spec.docs, args, leading)
  next = read.rest
  seen.typed = read.typed
  var lists: seq[(int, string, seq[string])]
    ## each list option: its index, its name as first spelt, the values of every time it was given
  var once: seq[int] ## the options given (but lists)
  for g in read.given:
    case g.kind
    of gkUnknown:
      # the options every command has are given before its name: say so, as that is the likely mistake
      let word = args[g.at]
      if g.text == "--user":
        return refuse(
          ~"unexpected option `{word}` (it goes before the command: `nch --user NAME COMMAND ...`)"
        )
      if g.text == "--db":
        return refuse(
          ~"unexpected option `{word}` (it goes before the command: `nch --db PATH COMMAND ...`)"
        )
      return refuse(~"unexpected option `{word}`")
    of gkPositional:
      if spec.positional == nil:
        return refuse(~"unexpected argument {g.text}")
      let why = spec.positional(p, g.text)
      if why.isSome:
        return why
    of gkOption:
      let name = g.text
      if g.option >= spec.opts.len:
        # `-y`, `--no`: the docs' last, accepted by every command
        if g.inline:
          return refuse(~"`{name}` does not take a value")
        let yOrN = if name == "--no": ynNo else: ynYes
        if seen.yOrN notin {ynAsk, yOrN}:
          return refuse(~"`-y` and `--no` together; choose one")
        seen.yOrN = yOrN
        continue
      let o = spec.opts[g.option]
      if o.arity in {aList, aListOrNone}:
        let why = o.refused(name, g.values)
        if why.isSome:
          return why
        var values = g.values
        if o.unit.isSome:
          for i, v in g.values:
            let fixed = o.unit.get.add(v, o.unit.get.unit)
            if fixed.isSome:
              seen.bare.add Bare(
                at: g.at - g.values.high + i,
                inName: g.inline,
                fixed: fixed.get,
                item: Unitless(option: name, value: v, unit: o.unit.get.unit),
              )
              values[i] = fixed.get
        let k = lists.mapIt(it[0]).find(g.option)
        if k < 0:
          lists.add (g.option, name, values)
        else:
          lists[k][2].add values
        continue
      if g.option in once:
        return refuse(~"`{name}` is given twice")
      once.add g.option
      var v = ""
      case o.arity
      of aFlag:
        if g.inline:
          return refuse(~"`{name}` does not take a value")
      of aOne, aOptional:
        if g.missing:
          return refuse(~"`{name}` needs a value")
        let why = o.refused(name, g.values)
        if why.isSome:
          return why
        if g.values.len > 0:
          v = g.values[0]
      of aPair:
        let both = o.metavar.get
        if g.inline:
          return
            refuse(~"`{name}` takes two values, after a space each: `{name} {both}`")
        if g.missing:
          return refuse(~"`{name}` needs two values: `{name} {both}`")
        let why = o.refused(name, g.values)
        if why.isSome:
          return why
        var second = g.values[1]
        if o.unit.isSome:
          # (the unit is the second's: the first names what it is of)
          let fixed = o.unit.get.add(second, o.unit.get.unit)
          if fixed.isSome:
            seen.bare.add Bare(
              at: g.at,
              inName: false,
              fixed: fixed.get,
              item: Unitless(option: name, value: second, unit: o.unit.get.unit),
            )
            second = fixed.get
        let why2 = o.applyPair(p, name, g.values[0], second)
        if why2.isSome:
          return why2
        continue
      of aList, aListOrNone:
        raiseAssert "taken above"
      if o.unit.isSome and v.len > 0:
        let fixed = o.unit.get.add(v, o.unit.get.unit)
        if fixed.isSome:
          seen.bare.add Bare(
            at: g.at,
            inName: g.inline,
            fixed: fixed.get,
            item: Unitless(option: name, value: v, unit: o.unit.get.unit),
          )
          v = fixed.get # (read as if it had been typed)
      let why = o.apply(p, name, v)
      if why.isSome:
        return why
  for (k, name, values) in lists:
    if values.len == 0 and spec.opts[k].arity == aList:
      return refuse(~"`{name}` needs a value")
    let why = spec.opts[k].applyList(p, name, values)
    if why.isSome:
      return why

func corrected(args: seq[string], bare: seq[Bare]): UnitFix =
  ## The arguments with the default unit added to each bare number.
  result.original = args
  result.args = args
  for b in bare:
    result.missing.add b.item
    let fixed = b.fixed
    result.args[b.at] =
      if b.inName:
        b.item.option & "=" & fixed
      else:
        fixed

proc parseOptionsFixing[P](
    args: seq[string],
    spec: Spec[P],
    p: var P,
    fix: var UnitFix,
    yOrN: var YesOrNo,
    typed: var Typed,
): Problem =
  ## Walk the arguments.  Returns the first problem found.  A bare number given to an option that has a default unit
  ## (`withUnit`) is read with the unit added, and `fix` says what was changed (`fix.missing` is empty if nothing was);
  ## `typed` is what was given, for the modes.
  var next = 0
  var seen: Walked
  result = walk(args, spec, p, false, next, seen)
  fix = corrected(args, seen.bare)
  fix.yOrN = seen.yOrN
  yOrN = seen.yOrN
  typed = seen.typed

proc parseOptions*[P](args: seq[string], spec: Spec[P], p: var P): Problem =
  ## Walk the arguments.  Returns the first problem found.  (For a spec with no option that wants a unit.)
  var fix: UnitFix
  var yOrN: YesOrNo
  var typed: Typed
  parseOptionsFixing(args, spec, p, fix, yOrN, typed)

proc parseLeading*[P](
    args: seq[string], spec: Spec[P], p: var P, next: var int
): Problem =
  ## Take the options at the start of the arguments, up to the first argument that is not one
  ## (the command, for the options every command has); `next` is where that is, `args.len` if
  ## there is none.  Returns the first problem found.
  next = args.len
  var seen: Walked
  walk(args, spec, p, true, next, seen)

func doc*[P](o: Opt[P]): OptDoc =
  ## The description of the option.
  OptDoc(
    names: o.names,
    metavar: o.metavar,
    help: o.help,
    arity: o.arity,
    completion: o.completion,
    unit: o.unit.map(
      proc(w: WantsUnit): string =
        w.unit
    ),
  )

func docs*[P](spec: Spec[P]): seq[OptDoc] =
  ## The descriptions of the options, in order.
  for o in spec.opts:
    result.add o.doc
  if not spec.noYes:
    result.add OptDoc(
      names: @yOrNNames,
      help: ~"answer every question (what would be deleted, a unit filled in) at once: yes, or no with `--no`; the question is still shown, and the answer; with neither and no terminal, the answer is no",
      arity: aFlag,
    )

func argsDoc*[P](spec: Spec[P]): ArgsDoc =
  ## The descriptions of the options, and of the positionals, for the shell.
  doAssert spec.positional != nil or spec.positionalDoc.completion.kind == ckNone,
    "a completion for a positional that is not taken"
  ArgsDoc(
    options: spec.docs,
    positional: spec.positionalDoc,
    modes: spec.modes,
    pieces: spec.pieces,
  )

func listOption*[P](
    nameList: openArray[string],
    apply: ApplyList[P],
    metavar: string,
    help: Line,
    completion = Completion(),
    valid: Check = Check(),
): Opt[P] =
  ## An option with any number of values, described.  Its name is plural and its values are separated by spaces.
  Opt[P](
    names: @nameList,
    arity: aList,
    applyList: apply,
    metavar: some(metavar),
    help: help,
    completion: completion,
    valid: valid,
  )

func parseFloatIn*(v: string, lo, hi: float, x: var float): bool =
  ## A number from `lo` up to `hi` (both included), not NaN or infinite.
  try:
    x = parseFloat(v)
  except ValueError:
    return false
  x == x and x >= lo and x <= hi and classify(x) notin {fcInf, fcNegInf}

func parseIntIn*(v: string, lo, hi: int, n: var int): bool =
  ## Read a whole number from `v` into `n` if it is between `lo` and `hi`; whether it was.
  try:
    n = parseInt(v)
  except ValueError:
    return false
  n >= lo and n <= hi

func described*[P](
    o: Opt[P],
    metavar: Option[string],
    help: Line,
    completion: Completion = Completion(),
    valid: Check = Check(),
): Opt[P] =
  ## The option with its description: how the usage shows its value (`metavar`), what it does (`help`), what completes
  ## it, and what its value may be in a page's address (`valid`).  (The templates below make options through this,
  ## because a template parameter called `help` would replace the field of that name.)
  result = o
  result.metavar = metavar
  result.help = help
  result.completion = completion
  result.valid = valid

# Building options.  The field is named in the template and so is a plain field access: the proc
# made is an ordinary one (no closure), as `Apply` needs.  Each kind carries the option's description.

template flag*(
    P: typedesc, nameList: openArray[string], field: untyped, help: Line
): Opt[P] =
  ## A described option without a value, which sets a bool field.
  described(
    Opt[P](
      names: @nameList,
      arity: aFlag,
      apply: proc(p: var P, name, value: string): Problem {.nimcall, raises: [].} =
        p.field = true
        fine,
    ),
    none(string),
    help,
    Completion(),
    Check(),
  )

template text*(
    P: typedesc,
    nameList: openArray[string],
    field: untyped,
    metavar: string,
    help: Line,
    completion: Completion = Completion(),
    valid: Check = Check(),
): Opt[P] =
  ## A described option with a value that is kept as it is.
  described(
    Opt[P](
      names: @nameList,
      arity: aOne,
      apply: proc(p: var P, name, value: string): Problem {.nimcall, raises: [].} =
        p.field = value
        fine,
    ),
    some(metavar),
    help,
    completion,
    valid,
  )

template number*(
    P: typedesc,
    nameList: openArray[string],
    field: untyped,
    lo, hi: float,
    what, metavar: string,
    help: Line,
    valid: Check = Check(),
): Opt[P] =
  ## A described option whose value is a number from `lo` to `hi`.
  described(
    Opt[P](
      names: @nameList,
      arity: aOne,
      apply: proc(p: var P, name, value: string): Problem {.nimcall, raises: [].} =
        var x = 0.0
        if not parseFloatIn(value, lo, hi, x):
          return valueIs(name, what, value)
        p.field = x
        fine,
    ),
    some(metavar),
    help,
    Completion(),
    valid,
  )

template whole*(
    P: typedesc,
    nameList: openArray[string],
    field: untyped,
    lo, hi: int,
    what, metavar: string,
    help: Line,
    valid: Check = Check(),
): Opt[P] =
  ## A described option whose value is a whole number from `lo` to `hi`.
  described(
    Opt[P](
      names: @nameList,
      arity: aOne,
      apply: proc(p: var P, name, value: string): Problem {.nimcall, raises: [].} =
        var n = 0
        if not parseIntIn(value, lo, hi, n):
          return valueIs(name, what, value)
        p.field = n
        fine,
    ),
    some(metavar),
    help,
    Completion(),
    valid,
  )

template custom*(
    P: typedesc,
    nameList: openArray[string],
    metavar: string,
    help: Line,
    completion: Completion = Completion(),
    valid: Check = Check(),
    body: untyped,
): Opt[P] =
  ## A described option with a value and its own handling: `body` sees `p`, `name` and `value` and gives the `Problem`
  ## (`fine`, or `refuse("...")`) as its last expression.
  described(
    Opt[P](
      names: @nameList,
      arity: aOne,
      apply: proc(
          p {.inject.}: var P, name {.inject.}, value {.inject.}: string
      ): Problem {.nimcall, raises: [].} =
        body,
    ),
    some(metavar),
    help,
    completion,
    valid,
  )

template customFlag*(
    P: typedesc, nameList: openArray[string], help: Line, body: untyped
): Opt[P] =
  ## A described option without a value and with its own handling: `body` sees `p` and `name` and gives the `Problem`.
  described(
    Opt[P](
      names: @nameList,
      arity: aFlag,
      apply: proc(
          p {.inject.}: var P, name {.inject.}, value: string
      ): Problem {.nimcall, raises: [].} =
        body,
    ),
    none(string),
    help,
  )

template optionalValue*(
    P: typedesc,
    nameList: openArray[string],
    metavar: string,
    help: Line,
    completion: Completion = Completion(),
    body: untyped,
): Opt[P] =
  ## A described option whose value may be left out (`nch --install-completion [SHELL]`): `body` sees `p`, `name` and
  ## `value` ("" if it was left out) and gives the `Problem`, as for `custom`.
  described(
    Opt[P](
      names: @nameList,
      arity: aOptional,
      apply: proc(
          p {.inject.}: var P, name {.inject.}, value {.inject.}: string
      ): Problem {.nimcall, raises: [].} =
        body,
    ),
    some(metavar),
    help,
    completion,
    Check(),
  )

template helpFlag*(B: typedesc): Opt[B] =
  ## `-h, --help`, for a builder `B` that has a `help` field.
  flag(B, ["-h", "--help"], help, ~"show this help")

proc parseModes*[B, M, T](
    args: seq[string],
    spec: Spec[B],
    start: B,
    finish: proc(mode: M, raw: B): Parsed[T] {.nimcall, raises: [].},
    present: seq[M],
): Parsed[T] =
  ## Read the arguments into a builder `B` (with a `help` field, set by `helpFlag`), find the mode they fit
  ## (`spec.modes`, one for each of the modes `present`, in their order), then `finish` it: the command's own step that
  ## turns what was read into valid parameters, knowing the mode (what is left to check is relations between values).
  ## The order: the walk (a value refused, an option given twice), help, the mode, `finish`, then a number given without
  ## its unit (asked about only when the rest is valid).  `present` is for commands made from one pattern, some without
  ## one of its modes (a kind of sector that cannot be deleted); the others have every mode of their enum.
  doAssert spec.modes.len == present.len, "a mode line for each mode"
  var raw = start
  var fix: UnitFix
  var yOrN: YesOrNo
  var typed: Typed
  let why = parseOptionsFixing(args, spec, raw, fix, yOrN, typed)
  if why.isSome:
    return problemWith[T](why.get)
  if raw.help:
    return helpAsked[T]()
  let m = grammarOf(spec.argsDoc).match(typed)
  case m.kind
  of mkProblem:
    return problemWith[T](m.why)
  of mkFits:
    result = finish(present[m.mode], raw)
  if result.kind == pkOk and fix.missing.len > 0:
    result = Parsed[T](kind: pkUnit, fix: fix)
  result.yOrN = yOrN

proc parseModes*[B, M, T](
    args: seq[string],
    spec: Spec[B],
    start: B,
    finish: proc(mode: M, raw: B): Parsed[T] {.nimcall, raises: [].},
): Parsed[T] =
  ## `parseModes` of a command with every mode of its enum `M`: `spec.modes` written with it, `@[cmAll: mode(...),
  ## cmEdit: ...]`, so that the compiler checks the order.
  var present: seq[M]
  for m in M:
    present.add m
  parseModes(args, spec, start, finish, present)
