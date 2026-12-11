## The command line of `nch ff`, parsed, and the declaration of a model as an editable type (`editable`), from which
## the options, the parse and the table are made.  Pure.

import std/[options, strformat, strutils]
import ../../../core/[line, markup]
import ../../library/args/args
import ../../library/editable/editable
import ../../library/ui/units
import ../../registry/subject/steps
import ../tags/tag
import ./[calc, completion]

{.push raises: [].}

const words* =
  Words(things: "models", every: "every model", selection: "models selection")
  ## how the models are named in the steps that involve their selection

type
  Raw* = editable.Raw[Model, Steps]

  ModelMode = enum ## the modes of `nch ff`, in the order of `modelModes`
    fmSelection
    fmFound
    fmAll
    fmDelete
    fmAdd
    fmEdit

  Params* = object
    ## What is asked: an action, and (to list or delete) the steps of the search.
    action*: Action[Model]
    search*: Search

func parseNumber(name, value: string, x: var float): Problem =
  if not parseFloatIn(value, -1.0e12, 1.0e12, x):
    return valueIs(name, "a number", value)
  fine

func parseSeconds(name, value: string, x: var int): Problem =
  let t = parseTimeSpan(value)
  if t.isNone or t.get.inSeconds != float(int(t.get.inSeconds)):
    return
      valueIs(name, "a duration in whole seconds with its unit (`60s`, `2m`)", value)
  x = int(t.get.inSeconds)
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
  fine

func showSeconds(s: int): string =
  fmt"{s}s"

func showDays(d: float): string =
  plainNumber(d) & "d"

func showPatterns(ps: seq[TagPattern]): Line =
  for k, p in ps:
    if k > 0:
      result.add span(" ")
    result.add ~"<tag {p}>"

func modelNameProblem(text: string): Option[string] =
  parseTag(text).problem

func modelPatternProblem(text: string): Option[string] =
  parsePattern(text).problem

func modelNameOf(m: Model): string =
  m.name

func renameModel(m: var Model, name: string) =
  m.name = name

func modelCheck(m: Model): Option[string] =
  problem(m)

func modelKind*(): Kind[Model, Steps] =
  ## A model, as an editable type: its attributes (each an option of `--add` and `--edit`, and a column).
  Kind[Model, Steps](
    one: "model",
    many: "models",
    nameOf: modelNameOf,
    rename: renameModel,
    nameProblem: modelNameProblem,
    patternProblem: modelPatternProblem,
    check: modelCheck,
    names: completesFrom(completeModels),
    bases: true,
    attrs: @[
      valueAttr(
        Model,
        Steps,
        "--gamma",
        gamma,
        "G",
        ~"the power in impulse = ((zone - ZERO) / (ONE - ZERO)) ^ G  (default 2)",
        "gamma",
        parseNumber,
        plainNumber,
      ),
      valueAttr(
        Model,
        Steps,
        "--zero",
        zero,
        "Z",
        ~"the zone with no impulse (default 1)",
        "zero",
        parseNumber,
        plainNumber,
      ),
      valueAttr(
        Model,
        Steps,
        "--one",
        one,
        "O",
        ~"the zone with an impulse of 1 per 10 seconds (default 6)",
        "one",
        parseNumber,
        plainNumber,
      ),
      valueAttr(
        Model,
        Steps,
        "--max-gap",
        maxGapS,
        "DURATION",
        ~"the longest gap in heart rate that is bridged, with its unit (default 60s; `2m`; whole seconds; a bare number is taken as seconds, after asking)",
        "max gap",
        parseSeconds,
        showSeconds,
        unitText = some("s"),
      ),
      valueAttr(
        Model,
        Steps,
        "--fitness-decay",
        fitnessDecayD,
        "DURATION",
        ~"the decay time of fitness, with its unit (default 42d; a bare number is taken as days, after asking)",
        "fitness decay",
        parseDays,
        showDays,
        unitText = some("d"),
      ),
      valueAttr(
        Model,
        Steps,
        "--fatigue-decay",
        fatigueDecayD,
        "DURATION",
        ~"the decay time of fatigue, with its unit (default 7d; a bare number is taken as days, after asking)",
        "fatigue decay",
        parseDays,
        showDays,
        unitText = some("d"),
      ),
      valueAttr(
        Model,
        Steps,
        "--fitness-scale",
        fitnessScale,
        "S",
        ~"the weight of fitness in form = FITNESS-SCALE * fitness - FATIGUE-SCALE * fatigue (default 1)",
        "fitness scale",
        parseNumber,
        plainNumber,
      ),
      valueAttr(
        Model,
        Steps,
        "--fatigue-scale",
        fatigueScale,
        "S",
        ~"the weight of fatigue in form (default 5)",
        "fatigue scale",
        parseNumber,
        plainNumber,
      ),
      listAttr(
        Model,
        Steps,
        "--tags",
        patterns,
        "PATTERN...",
        ~"the activities that count: those with a tag matching every pattern (`sport:cycling*`); none (`--tags` alone, the default) counts them all",
        "tags",
        parsePatterns,
        showPatterns,
      ),
    ],
  )

func modelModes(kind: Kind[Model, Steps]): seq[Mode] =
  ## The modes, one for each `ModelMode`: those that list and delete, then `--add` and `--edit` (`changeMode`).
  @[
    fmSelection: mode("", ~"the models selection"),
    fmFound:
      mode("--names PATTERN... [--within | --also] [--select]", ~"the models named"),
    fmAll: mode("--all [--select]", ~"every model"),
    fmDelete: mode(
      "[--names PATTERN... [--within] | --all] --delete",
      ~"delete them (with neither, the selection)",
    ),
    fmAdd: changeMode(kind, akAdd),
    fmEdit: changeMode(kind, akEdit),
  ]

func modelSpec*(): Spec[Raw] =
  ## The options of `nch ff`, and its modes.
  let kind = modelKind()
  Spec[Raw](
    modes: modelModes(kind),
    pieces: @[valuesPiece(kind)],
    opts: options(kind) & stepOptions(Raw, words) & @[helpFlag(Raw)],
  )

func finish(mode: ModelMode, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  let asked =
    case mode
    of fmSelection, fmFound, fmAll: akList
    of fmDelete: akDelete
    of fmAdd: akAdd
    of fmEdit: akEdit
  let action = actionOf(raw, asked)
  if action.kind != pkOk:
    return Parsed[Params](kind: pkProblem, why: action.why)
  parsedOk(
    Params(
      action: action.params, search: searchOf(raw.steps, criteria = raw.names.len > 0)
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes (`modelModes`).
  parseModes(args, modelSpec(), Raw(kind: modelKind(), draft: defaultModel()), finish)
