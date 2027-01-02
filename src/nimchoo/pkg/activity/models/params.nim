## The command lines of `nch impulses` and `nch models`, parsed, and the declarations of an impulse and of a model as
## editable types (`editable`), from which the options, the parse and the tables are made.  The modes and the steps are
## the same for both.  Pure.

import std/[algorithm, options, sequtils, strutils]
import ../../../core/[line, markup]
import ../../library/args/args
import ../../library/editable/editable
import ../../library/ui/units
import ../../registry/subject/steps
import ../tags/tag
import ./[calc, completion, curve, models]

{.push raises: [].}

type
  Raw*[T] = editable.Raw[T, Steps]

  NamedMode = enum ## the modes of both commands, in the order of `modesOf`
    nmSelection
    nmFound
    nmAll
    nmDelete
    nmAdd
    nmEdit

  Params*[T] = object
    ## What is asked: an action, and (to list or delete) the steps of the search.
    action*: Action[T]
    search*: Search

func wordsOf*(T: typedesc[Named]): Words =
  ## How they are named in the steps that involve their selection.
  when T is Impulse:
    Words(things: "impulses", every: "every impulse", selection: "impulses selection")
  else:
    Words(things: "models", every: "every model", selection: "models selection")

func parseNumber(name, value: string, x: var float): Problem =
  if not parseFloatIn(value, -1.0e12, 1.0e12, x):
    return valueIs(name, "a number", value)
  fine

func parseDays(name, value: string, x: var float): Problem =
  let t = parseTimeSpan(value)
  if t.isNone:
    return valueIs(name, "a duration with its unit (`42d`, `36h`)", value)
  x = t.get.inDays
  fine

func parsePatterns(name: string, values: seq[string], x: var seq[TagPattern]): Problem =
  x = @[]
  for v in values:
    let (p, why) = parsePattern(v)
    if why.isSome:
      return refuse(plain(why.get))
    x.add p.get
  x = x.sortedByIt($it).deduplicate # (as they are read from the database)
  fine

func showDays(d: float): string =
  plainNumber(d) & "d"

func showPatterns(ps: seq[TagPattern]): Line =
  for k, p in ps:
    if k > 0:
      result.add span(" ")
    result.add ~"<tag {p}>"

func nameProblem(text: string): Option[string] =
  parseTag(text).problem

func patternProblem(text: string): Option[string] =
  parsePattern(text).problem

func parseName(name, value: string, x: var string): Problem =
  let why = nameProblem(value)
  if why.isSome:
    return refuse(plain(why.get))
  x = value
  fine

func asItIs(x: string): string =
  x

func nameOf[T: Named](t: T): string =
  t.name

func rename[T: Named](t: var T, name: string) =
  t.name = name

func check[T: Named](t: T): Option[string] =
  problem(t)

func impulseAttrs(): seq[Attr[Impulse, Steps]] =
  @[
    valueAttr(
      Impulse,
      Steps,
      "--gamma",
      gamma,
      "G",
      ~"the power in impulse = ((zone - ZERO) / (ONE - ZERO)) ^ G  (2 in the one everyone starts with)",
      "gamma",
      parseNumber,
      plainNumber,
    ),
    valueAttr(
      Impulse,
      Steps,
      "--zero",
      zero,
      "Z",
      ~"the zone with no impulse (1 in the one everyone starts with)",
      "zero",
      parseNumber,
      plainNumber,
    ),
    valueAttr(
      Impulse,
      Steps,
      "--one",
      one,
      "O",
      ~"the zone with an impulse of 1 per 10 seconds (6 in the one everyone starts with)",
      "one",
      parseNumber,
      plainNumber,
    ),
  ]

func modelAttrs(): seq[Attr[Model, Steps]] =
  @[
    valueAttr(
      Model,
      Steps,
      "--impulse",
      impulse,
      "NAME",
      ~"the impulse that is added up (see `nch impulses`)",
      "impulse",
      parseName,
      asItIs,
      offers = completesFrom(completeImpulses),
    ),
    valueAttr(
      Model,
      Steps,
      "--decay",
      decayD,
      "DURATION",
      ~"the decay time, with its unit: after it, a ride counts for about a third (`42d`; a bare number is taken as days, after asking)",
      "decay",
      parseDays,
      showDays,
      unitText = some("d"),
    ),
    listAttr(
      Model,
      Steps,
      "--tags",
      patterns,
      "PATTERN...",
      ~"the activities that count: those with a tag matching every pattern (`sport:cycling*`); none (`--tags` alone, or never given) counts them all",
      "tags",
      parsePatterns,
      showPatterns,
    ),
  ]

func kindOf*(T: typedesc[Named]): Kind[T, Steps] =
  ## An impulse or a model, as an editable type: its attributes (each an option of `--add` and `--edit`, and a column).
  result = Kind[T, Steps](
    nameOf: nameOf[T],
    rename: rename[T],
    nameProblem: nameProblem,
    patternProblem: patternProblem,
    check: check[T],
    bases: true,
  )
  when T is Impulse:
    result.one = "impulse"
    result.many = "impulses"
    result.names = completesFrom(completeImpulses)
    result.attrs = impulseAttrs()
  else:
    result.one = "model"
    result.many = "models"
    result.names = completesFrom(completeModels)
    result.attrs = modelAttrs()

func modesOf(words: Words, add, edit: Mode): seq[Mode] =
  ## The modes, one for each `NamedMode`: those that list and delete, then `--add` and `--edit` (`changeMode`).
  @[
    nmSelection: mode("", ~"the {words.selection}"),
    nmFound: mode(
      "--names PATTERN... [--within | --also] [--select]", ~"the {words.things} named"
    ),
    nmAll: mode("--all [--select]", ~"{words.every}"),
    nmDelete: mode(
      "[--names PATTERN... [--within] | --all] --delete",
      ~"delete them (with neither, the selection)",
    ),
    nmAdd: add,
    nmEdit: edit,
  ]

func specOf*(T: typedesc[Named]): Spec[Raw[T]] =
  ## The options of the command, and its modes.
  let kind = kindOf(T)
  Spec[Raw[T]](
    modes: modesOf(wordsOf(T), changeMode(kind, akAdd), changeMode(kind, akEdit)),
    pieces: @[valuesPiece(kind)],
    opts: options(kind) & stepOptions(Raw[T], wordsOf(T)) & @[helpFlag(Raw[T])],
  )

func impulseDocs(): ArgsDoc =
  specOf(Impulse).argsDoc

func modelDocs(): ArgsDoc =
  specOf(Model).argsDoc

func docsOf*(T: typedesc[Named]): ArgsDoc =
  ## The arguments of the command, described.
  when T is Impulse:
    impulseDocs()
  else:
    modelDocs()

func unbased[T](raw: Raw[T]): seq[string] =
  ## The values `--add` lacks with no `--base`: every one of a single value (the patterns may be left out: none, every
  ## activity counts).
  for a in raw.kind.attrs:
    if a.opt.arity == aOne and a.opt.names[0] notin raw.given:
      result.add a.opt.names[0]

func finish[T](mode: NamedMode, raw: Raw[T]): Parsed[Params[T]] =
  ## The parameters of the mode found (the modes say what goes together).  `--add` with no `--base` gives every value,
  ## so that what a thing is made from is always said.
  let asked =
    case mode
    of nmSelection, nmFound, nmAll: akList
    of nmDelete: akDelete
    of nmAdd: akAdd
    of nmEdit: akEdit
  let action = actionOf(raw, asked)
  if action.kind != pkOk:
    return Parsed[Params[T]](kind: pkProblem, why: action.why)
  if asked == akAdd and raw.base.isNone and unbased(raw).len > 0:
    return problemWith[Params[T]](
      ~"`--add` needs `--base NAME` (the {raw.kind.one} to copy), or every value (missing " &
        codeList(unbased(raw)) & ~")"
    )
  parsedOk(
    Params[T](
      action: action.params, search: searchOf(raw.steps, criteria = raw.names.len > 0)
    )
  )

proc parseImpulses(args: seq[string]): Parsed[Params[Impulse]] =
  parseModes(
    args, specOf(Impulse), Raw[Impulse](kind: kindOf(Impulse)), finish[Impulse]
  )

proc parseModels(args: seq[string]): Parsed[Params[Model]] =
  parseModes(args, specOf(Model), Raw[Model](kind: kindOf(Model)), finish[Model])

proc parseArgs*(T: typedesc[Named], args: seq[string]): Parsed[Params[T]] =
  ## The command line, in one of the modes (`modesOf`).
  when T is Impulse:
    parseImpulses(args)
  else:
    parseModels(args)
