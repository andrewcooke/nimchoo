## The command line of `nch landmarks`, parsed, and the declaration of a landmark as an editable type (`editable`), from
## which the options of `--add` and `--edit`, `--names`, `--delete` and the table are made.  Pure.

import std/[options, strutils]
import ../../../core/[line, markup]
import ../../library/args/args
import ../../library/editable/editable
import ../../library/geo/position
import ../../library/near/near
import ../../library/ui/units
import ./[completion, landmarks]
export position.Position, near.Locus, near.LocusKind

{.push raises: [].}

type
  PointKind* = enum
    ptGiven ## a position, or a place's name
    ptReturn
      ## `return`: where the user's selected ride turned round (`rides.selectedReturn`)

  Point* = object ## where, as `--near` and `--at` say it
    case kind*: PointKind
    of ptGiven:
      locus*: Locus
    of ptReturn:
      discard

  Mark* = object
    ## A landmark as the command edits it (`editable`): as stored, and where it is to be, as given (`--at`: found when
    ## the command runs, as a place's name and `return` need the database).
    id*: int64
    name*: string
    lon*, lat*, radiusM*: float
    at*: Option[Point]

  Suggesting* = object
    ## What only `nch landmarks` reads (`editable.Raw`'s own part): where the suggestions come from, and the one picked.
    search*: string
    near*: Option[Point]
    pick*: int ## 1-based; 0: none

  Raw* = editable.Raw[Mark, Suggesting]

  SuggestKind* = enum
    skSearch
    skNear

  Suggest* = object ## where the suggestions come from
    case kind*: SuggestKind
    of skSearch:
      text*: string
    of skNear:
      near*: Point ## resolved by the command

  LandmarkAction* = enum
    laSuggest ## suggest features, by name or round a position
    laAddPicked ## make a landmark at a suggestion
    laChange ## list, add at a position, edit, delete (`editable`)

  LandmarkMode = enum ## the modes, in the order of `landmarkModes`
    lmList
    lmFound
    lmSearch
    lmNear
    lmAdd
    lmEdit
    lmDelete

  Params* = object
    case action*: LandmarkAction
    of laSuggest:
      suggest*: Suggest
    of laAddPicked:
      name*: string
      suggestions*: Suggest
      pick*: int ## 1-based
      radiusM*: float
    of laChange:
      change*: Action[Mark] ## (`akAdd`: at the position given, `Mark.at`)

const returnWord* = "return"
  ## the point of return of the selected ride, given for a position

func parsePoint*(v: string): Option[Point] =
  ## `return` (any case), or what `near.parseLocus` reads.
  if v.toLowerAscii == returnWord:
    return some(Point(kind: ptReturn))
  let l = parseLocus(v)
  if l.isSome:
    some(Point(kind: ptGiven, locus: l.get))
  else:
    none(Point)

func markOf*(l: Landmark): Mark =
  ## The landmark, to be edited.
  Mark(id: l.id, name: l.name, lon: l.lon, lat: l.lat, radiusM: l.radiusM)

func markName(m: Mark): string =
  m.name

func renameMark(m: var Mark, name: string) =
  m.name = name

func markCheck(m: Mark): Option[string] =
  sizeProblem(m.radiusM)

func parseSize(name, value: string, x: var float): Problem =
  let d = parseDistance(value)
  if d.isNone:
    return
      valueIs(name, "a distance with its unit, more than 0 (`500m`, `1.5km`)", value)
  let size = sizeProblem(d.get.inMetres)
  if size.isSome:
    return refuse(~"{size.get}, not {value}")
  x = d.get.inMetres
  fine

const place = "LAT,LON|PLACE|return"

func landmarkKind*(): Kind[Mark, Suggesting] =
  ## A landmark, as an editable type: where it is (`--at`) and its size, each an option of `--add` and `--edit`, and a
  ## column.
  Kind[Mark, Suggesting](
    one: "landmark",
    many: "landmarks",
    nameOf: markName,
    rename: renameMark,
    nameProblem: placeNameProblem,
    patternProblem: placeNameProblem,
    check: markCheck,
    names: completesFrom(completeLandmarks),
    bases: false,
    attrs: @[
      Attr[Mark, Suggesting](
        opt: Opt[Raw](
          names: @["--at"],
          arity: aOne,
          apply: proc(
              p: var Raw, name, value: string
          ): Problem {.nimcall, raises: [].} =
            p.draft.at = parsePoint(value)
            if p.draft.at.isNone:
              return refuse(
                ~"`--at` is a position as LAT,LON in degrees, a place's name or `return` (not '{value}')"
              )
            p.given.add "--at"
            fine,
          metavar: some(place),
          help: ~"where the landmark is (when not at a suggestion): a position, a place's name or `return` (as `--near`)",
        ),
        copy: proc(dst: var Mark, src: Mark) {.nimcall, noSideEffect, raises: [].} =
          dst.at = src.at,
        heading: "position",
        show: proc(m: Mark): Line {.nimcall, noSideEffect, raises: [].} =
          plain(positionText((lon: m.lon, lat: m.lat))),
        right: false,
      ),
      valueAttr(
        Mark,
        Suggesting,
        "--size",
        radiusM,
        "DISTANCE",
        ~"the radius of the landmark's own circle, with its unit (100m to 20km; default 1km; `500m`, `1.5km`; a bare number is taken as metres, after asking)",
        "radius/km",
        parseSize,
        kmNumber,
        unitText = some("m"),
      ),
    ],
  )

func landmarkModes(kind: Kind[Mark, Suggesting]): seq[Mode] =
  ## The modes, one for each `LandmarkMode`.
  @[
    lmList: mode("", ~"list the landmarks"),
    lmFound: mode("--names PATTERN...", ~"the landmarks named"),
    lmSearch: mode("--search TEXT", ~"suggest places by name"),
    lmNear: mode("--near " & place, ~"suggest places round a point"),
    lmAdd: mode(
      "--add NAME ((--search TEXT | --near " & place & ") --pick N | --at " & place &
        ") [--size DISTANCE]",
      ~"make a landmark at a suggestion, or at a point",
    ),
    lmEdit: changeMode(kind, akEdit),
    lmDelete: mode("--names PATTERN... --delete", ~"delete the landmarks named"),
  ]

func landmarkSpec*(): Spec[Raw] =
  ## The options of `nch landmarks`, and its modes.
  let kind = landmarkKind()
  Spec[Raw](
    modes: landmarkModes(kind),
    pieces: @[valuesPiece(kind)],
    opts:
      options(kind) &
      @[
        custom(
          Raw,
          ["--search"],
          "TEXT",
          ~"suggest features of GeoNames whose name holds TEXT (any kind: streams, farms, parks ...), numbered; only places whose cells have been read can be found (the places you have ridden)",
          body = (p.steps.search = value; fine),
        ),
        custom(
          Raw,
          ["--near"],
          place,
          ~"suggest the features within 2 km of a position, of a place (a landmark, else the likeliest of the places that have the name, or it as a word or part of theirs, among those the names were loaded for), or of `return`, where your one selected ride turned round (its point furthest from the start); nearest first, numbered (the names for that area are fetched if need be)",
          body = (
            block:
              p.steps.near = parsePoint(value)
              if p.steps.near.isNone:
                return refuse(
                  ~"`--near` is a position as LAT,LON in degrees, a place's name or `return` (not '{value}')"
                )
              fine
          ),
        ),
        custom(
          Raw,
          ["--pick"],
          "N",
          ~"(with `--add`) the number of the suggestion to make the landmark at",
          body = (
            block:
              try:
                p.steps.pick = parseInt(value)
              except ValueError:
                return refuse(~"`--pick` is the number of a suggestion (not '{value}')")
              if p.steps.pick < 1:
                return refuse(~"`--pick` is the number of a suggestion, from 1")
              fine
          ),
        ),
        helpFlag(Raw),
      ],
  )

func finish(mode: LandmarkMode, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  func source(): Suggest =
    if raw.steps.near.isSome:
      Suggest(kind: skNear, near: raw.steps.near.get)
    else:
      Suggest(kind: skSearch, text: raw.steps.search)

  let asked =
    case mode
    of lmSearch, lmNear:
      return parsedOk(Params(action: laSuggest, suggest: source()))
    of lmList, lmFound:
      akList
    of lmAdd:
      akAdd
    of lmEdit:
      akEdit
    of lmDelete:
      akDelete
  let action = actionOf(raw, asked)
  if action.kind != pkOk:
    return Parsed[Params](kind: pkProblem, why: action.why)
  let a = action.params
  if a.kind == akAdd and raw.draft.at.isNone:
    return parsedOk(
      Params(
        action: laAddPicked,
        name: a.name,
        suggestions: source(),
        pick: raw.steps.pick,
        radiusM: raw.draft.radiusM,
      )
    )
  parsedOk(Params(action: laChange, change: a))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes (`landmarkModes`).
  parseModes(
    args,
    landmarkSpec(),
    Raw(kind: landmarkKind(), draft: Mark(radiusM: defaultRadiusM)),
    finish,
  )
