## The shared piece of the editable types: a type declares its attributes once (`Kind`), and its
## command's options, their help, the parse of what is asked (`Action`: list, `--add NAME`, `--edit NAME`, `--delete`),
## applying the values given, and the table are made from that.  Reading and writing the type's tables stays with its
## package.

import std/[options, sequtils, strutils]
import ../../../core/[line, markup, optdoc, ruled]
import ../args/args
import ../ui/vocabulary

{.push raises: [].}

type
  NoSteps* = object ## `X` for a type that is not a subject: nothing to add to the parse

  Raw*[T, X] = object
    ## What the options fill in.  `steps` is the command's own (`X`): a type that is also a subject has the steps of its
    ## selection there (its command adds `subject/stepOptions`, which fill a field of that name); another, an empty object.
    help*: bool
    kind*: Kind[T, X]
      ## the declaration (the parse is made of plain procs: they read it here)
    add*, edit*, base*, rename*: Option[string]
    names*: seq[string] ## `--names`: patterns of names
    draft*: T ## the values given, on a blank `T`
    given*: seq[string] ## the options of the attributes given (`--gamma`), in order
    steps*: X

  Attr*[T, X] = object
    ## An attribute: its option, how it is copied from the values given, and its column.
    opt*: Opt[Raw[T, X]]
    copy*: proc(dst: var T, src: T) {.nimcall, noSideEffect, raises: [].}
    heading*: string ## its name ("fitness decay"; the cells have the unit: "42d")
    show*: proc(t: T): Line {.nimcall, noSideEffect, raises: [].}
    right*: bool ## the column is aligned to the right (numbers)

  Kind*[T, X] = object ## An editable type, declared once.
    one*, many*: string ## "model", "models"
    attrs*: seq[Attr[T, X]]
    nameOf*: proc(t: T): string {.nimcall, noSideEffect, raises: [].}
    rename*: proc(t: var T, name: string) {.nimcall, noSideEffect, raises: [].}
    nameProblem*:
      proc(text: string): Option[string] {.nimcall, noSideEffect, raises: [].}
      ## what is wrong with a text as a name (none if nothing is)
    patternProblem*:
      proc(text: string): Option[string] {.nimcall, noSideEffect, raises: [].}
      ## the same for a pattern of names
    check*: proc(t: T): Option[string] {.nimcall, noSideEffect, raises: [].}
      ## what is wrong with a whole thing (the rules beyond each attribute's)
    names*: Completion ## what completes a name
    bases*: bool
      ## whether `--add` copies another (`--base NAME`); if not, it starts from the type's blank, and the type's command
      ## may write its own line for `--add` (landmarks: where from)

  ActionKind* = enum
    akList ## show them (the names, or a selection)
    akAdd
    akEdit
    akDelete

  Action*[T] = object ## What is asked, valid as far as the command line can say.
    draft*: T
    given*: seq[string]
    names*: seq[string] ## patterns, each valid (`akList`, `akDelete`)
    case kind*: ActionKind
    of akList, akDelete:
      discard
    of akAdd:
      name*: string
      base*: Option[string]
        ## the one copied (none: the type's blank, which the command fills)
    of akEdit:
      target*: string
      newName*: Option[string]

# The options.  Each is a plain proc (as `Apply` needs), generic in the type.

proc takeAdd[T, X](
    p: var Raw[T, X], name, value: string
): Problem {.nimcall, raises: [].} =
  p.add = some(value)
  fine

proc takeBase[T, X](
    p: var Raw[T, X], name, value: string
): Problem {.nimcall, raises: [].} =
  p.base = some(value)
  fine

proc takeEdit[T, X](
    p: var Raw[T, X], name, value: string
): Problem {.nimcall, raises: [].} =
  p.edit = some(value)
  fine

proc takeRename[T, X](
    p: var Raw[T, X], name, value: string
): Problem {.nimcall, raises: [].} =
  p.rename = some(value)
  fine

proc takeDelete[T, X](
    p: var Raw[T, X], name, value: string
): Problem {.nimcall, raises: [].} =
  fine # (the mode says it)

proc takeNames[T, X](
    p: var Raw[T, X], name: string, values: seq[string]
): Problem {.nimcall, raises: [].} =
  p.names.add values
  fine

func one[T, X](
    names: openArray[string],
    apply: Apply[Raw[T, X]],
    metavar: Option[string],
    help: Line,
    completion = Completion(),
): Opt[Raw[T, X]] =
  ## An option of the type's command: with a value if it has a `metavar`, else a flag.
  Opt[Raw[T, X]](
    names: @names,
    arity: (if metavar.isSome: aOne else: aFlag),
    apply: apply,
    metavar: metavar,
    help: help,
    completion: completion,
  )

func options*[T, X](kind: Kind[T, X]): seq[Opt[Raw[T, X]]] =
  ## The options of the type's command, in the order of its usage: the names to list, the actions, then the attributes.
  result = @[
    listOption[Raw[T, X]](
      ["--names"],
      takeNames[T, X],
      "PATTERN...",
      ~"the {kind.many} with any of these names (case and accents aside; `*` is anything: `cycling:*`)",
      completion = kind.names,
    ),
    one[T, X](
      ["--add"],
      takeAdd[T, X],
      some("NAME"),
      ~"make a {kind.one} called NAME, with the values given (`VALUES`)",
    ),
  ]
  if kind.bases:
    result.add one[T, X](
      ["--base"],
      takeBase[T, X],
      some("NAME"),
      ~"(with `--add`) copy the values of that {kind.one}, then use those given",
      kind.names,
    )
  result &=
    @[
      one[T, X](
        ["--edit"],
        takeEdit[T, X],
        some("NAME"),
        ~"change that {kind.one}: the values given (`VALUES`), or `--rename`",
        kind.names,
      ),
      one[T, X](
        ["--rename"], takeRename[T, X], some("NEW"), ~"(with `--edit`) the new name"
      ),
      one[T, X](
        ["--delete"],
        takeDelete[T, X],
        none(string),
        ~"delete the {kind.many} listed (with no criteria, the selection).  It asks first, saying which (`-y` answers yes)",
      ),
    ]
  for a in kind.attrs:
    result.add a.opt

# What the type's package writes for each attribute.

template valueAttr*(
    T, X: typedesc,
    optName: static string,
    field: untyped,
    metavarText: string,
    helpLine: Line,
    headingText: string,
    parseValue: untyped,
    showValue: untyped,
    rightAligned = true,
    unitText = none(string),
): Attr[T, X] =
  ## An attribute with one value: `parseValue(name, value, x: var F): Problem` reads it into `x` (the field's type), and
  ## `showValue(x): string` writes it in the table.  `unitText`: what a bare number is taken to have, after asking (none:
  ## the value has no unit).
  Attr[T, X](
    opt: Opt[Raw[T, X]](
      names: @[optName],
      arity: aOne,
      apply: proc(
          p: var Raw[T, X], name, value: string
      ): Problem {.nimcall, raises: [].} =
        var x: typeof(p.draft.field)
        let why = parseValue(name, value, x)
        if why.isSome:
          return why
        p.draft.field = x
        p.given.add optName
        fine,
      metavar: some(metavarText),
      help: helpLine,
      unit: unitText.map(
        proc(u: string): WantsUnit =
          WantsUnit(unit: u, add: plainAddUnit)
      ),
    ),
    copy: proc(dst: var T, src: T) {.nimcall, noSideEffect, raises: [].} =
      dst.field = src.field,
    heading: headingText,
    show: proc(t: T): Line {.nimcall, noSideEffect, raises: [].} =
      plain(showValue(t.field)),
    right: rightAligned,
  )

template listAttr*(
    T, X: typedesc,
    optName: static string,
    field: untyped,
    metavarText: string,
    helpLine: Line,
    headingText: string,
    parseValue: untyped,
    showValue: untyped,
): Attr[T, X] =
  ## An attribute with any number of values (none is a value: `--tags` alone clears them): `parseValue(name, values, x:
  ## var F): Problem` and `showValue(x): Line`.
  Attr[T, X](
    opt: Opt[Raw[T, X]](
      names: @[optName],
      arity: aListOrNone,
      applyList: proc(
          p: var Raw[T, X], name: string, values: seq[string]
      ): Problem {.nimcall, raises: [].} =
        var x: typeof(p.draft.field)
        let why = parseValue(name, values, x)
        if why.isSome:
          return why
        p.draft.field = x
        p.given.add optName
        fine,
      metavar: some(metavarText),
      help: helpLine,
    ),
    copy: proc(dst: var T, src: T) {.nimcall, noSideEffect, raises: [].} =
      dst.field = src.field,
    heading: headingText,
    show: proc(t: T): Line {.nimcall, noSideEffect, raises: [].} =
      showValue(t.field),
    right: false,
  )

# What is asked.

func changeMode*[T, X](kind: Kind[T, X], asked: ActionKind): Mode =
  ## The mode of `--add` or `--edit` (`core/modes`), for the type's command to put beside those that list and delete;
  ## `VALUES` is `valuesPiece`.  `--edit` changes something: a new name or a value.
  case asked
  of akAdd:
    if kind.bases:
      mode("--add NAME [--base NAME] [VALUES]", ~"make a {kind.one}")
    else:
      mode("--add NAME [VALUES]", ~"make a {kind.one}")
  of akEdit:
    mode("--edit NAME ([--rename NEW] [VALUES])", ~"change a {kind.one}")
  of akList, akDelete:
    raiseAssert "the type's command has its own modes to list and delete"

func valuesPiece*[T, X](kind: Kind[T, X]): Piece =
  ## `VALUES`: any of the attributes' options, as the lines of `changeMode` name them.
  var parts: seq[string]
  for a in kind.attrs:
    parts.add "[" & a.opt.names[0] & a.opt.doc.valueText & "]"
  piece("VALUES", parts.join(" "), ~"a value of the {kind.one}")

func actionOf*[T, X](raw: Raw[T, X], asked: ActionKind): Parsed[Action[T]] =
  ## The action of the mode found (`asked`: its modes say which options go together), or what is wrong with the names
  ## given.  (The values given are checked against the rest of the thing only when it is made: `made`, `edited` and
  ## `Kind.check`.)
  let kind = raw.kind
  func bad(why: Line): Parsed[Action[T]] =
    problemWith[Action[T]](why)

  for n in raw.names:
    let why = kind.patternProblem(n)
    if why.isSome:
      return bad(plain(why.get))
  for n in [raw.add, raw.rename].filterIt(it.isSome):
    let why = kind.nameProblem(n.get)
    if why.isSome:
      return bad(plain(why.get))
  case asked
  of akAdd:
    parsedOk(
      Action[T](
        kind: akAdd,
        draft: raw.draft,
        given: raw.given,
        name: raw.add.get,
        base: raw.base,
      )
    )
  of akEdit:
    parsedOk(
      Action[T](
        kind: akEdit,
        draft: raw.draft,
        given: raw.given,
        target: raw.edit.get,
        newName: raw.rename,
      )
    )
  of akDelete:
    parsedOk(Action[T](kind: akDelete, names: raw.names))
  of akList:
    parsedOk(Action[T](kind: akList, names: raw.names))

func withGiven[T, X](kind: Kind[T, X], start: T, a: Action[T]): T =
  result = start
  for g in a.given:
    for at in kind.attrs:
      if g in at.opt.names:
        at.copy(result, a.draft)

func made*[T, X](kind: Kind[T, X], a: Action[T], base: T): T =
  ## The thing `--add` makes: the values of `base`, then those given, called by the name given.  (`kind.check` says
  ## whether it can be.)
  doAssert a.kind == akAdd
  result = kind.withGiven(base, a)
  kind.rename(result, a.name)

func edited*[T, X](kind: Kind[T, X], a: Action[T], old: T): T =
  ## What `--edit` makes of `old`: the values given, and the new name if there is one.
  doAssert a.kind == akEdit
  result = kind.withGiven(old, a)
  if a.newName.isSome:
    kind.rename(result, a.newName.get)

# The table.

func table*[T, X](
    kind: Kind[T, X], things: seq[T], selected: seq[bool], room: Room
): seq[Line] =
  ## The things as a table (`core/ruled`, unlined: a result listed): the name, then each attribute.  A selected one is a band in the selection's
  ## style (where there is no colour, `room.marked`, in brackets too).  No lines if there are none.
  if things.len == 0:
    return
  var header = @[kind.one]
  var right: set[0 .. 31]
  for k, a in kind.attrs:
    header.add a.heading
    if a.right:
      right.incl k + 1
  var cells: seq[seq[Line]]
  var styles: seq[seq[StyleName]]
  for k, t in things:
    var row = @[plain(kind.nameOf(t))]
    for a in kind.attrs:
      row.add a.show(t)
    cells.add row
    styles.add(
      if selected[k]:
        @[selectedStyle]
      else:
        @[]
    )
  for l in ruledRows(
    header, cells, room, right = right, rowStyles = styles, lined = false
  ):
    result.add(
      if room.marked:
        bracketed(l.line, l.row >= 0 and selected[l.row])
      else:
        l.line
    )

func sayList*(names: openArray[string]): string =
  ## "a, b and c"
  if names.len <= 1:
    names.join("")
  else:
    names[0 ..^ 2].join(", ") & " and " & names[^1]
