## The command line of `nch landmarks`, parsed.  Pure.

import ../../library/args/args
import ../../library/ui/units
import ./completion
import std/[options, strutils]
import ./landmarks
import ../../library/geo/position
import ../../library/near/near
export position.Position, near.Locus, near.LocusKind

{.push raises: [].}

type
  LandmarkAction* = enum
    laList ## show the landmarks
    laSearch ## suggest features by name
    laNear ## suggest features round a position
    laAddPicked ## make a landmark at a suggestion
    laAddAt ## make a landmark at a position
    laDelete

  LandmarkMode = enum ## the modes, in the order of `landmarkModes`
    lmList
    lmSearch
    lmNear
    lmAdd
    lmDelete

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

  SuggestKind* = enum
    skSearch
    skNear

  Suggest* = object ## where the suggestions come from
    case kind*: SuggestKind
    of skSearch:
      text*: string
    of skNear:
      near*: Point ## resolved by the command

  PickedLandmark* = object ## `--add NAME` at suggestion `pick` of `from`
    name*: string
    suggestions*: Suggest
    pick*: int ## 1-based
    radiusM*: float
    rename*: bool ## name again the user's rides near it

  PlacedLandmark* = object ## `--add NAME --at LAT,LON`
    name*: string
    at*: Point
    radiusM*: float
    rename*: bool ## name again the user's rides near it

  DeletedLandmark* = object
    name*: string
    rename*: bool ## name again the user's rides that went through it

  Params* = object
    case action*: LandmarkAction
    of laList:
      discard
    of laSearch, laNear:
      suggest*: Suggest
    of laAddPicked:
      picked*: PickedLandmark
    of laAddAt:
      placed*: PlacedLandmark
    of laDelete:
      deleted*: DeletedLandmark

  Raw = object ## what the options fill in
    help: bool
    name, search: string
    near, at: Option[Point]
    pick: int
    radiusM: float
    rename: bool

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

func landmarkModes(): seq[Mode] =
  ## The modes, one for each `LandmarkMode`.
  let place = "LAT,LON|PLACE|return"
  @[
    lmList: mode("", ~"list the landmarks"),
    lmSearch: mode("--search TEXT", ~"suggest places by name"),
    lmNear: mode("--near " & place, ~"suggest places round a point"),
    lmAdd: mode(
      "--add NAME ((--search TEXT | --near " & place & ") --pick N | --at " & place &
        ") [--size DISTANCE] [--rename]",
      ~"make a landmark at a suggestion, or at a point",
    ),
    lmDelete: mode("--delete NAME [--rename]", ~"delete a landmark"),
  ]

func landmarkSpec*(): Spec[Raw] =
  ## The options of `nch landmarks`, and its modes.
  Spec[Raw](
    modes: landmarkModes(),
    opts: @[
      text(
        Raw,
        ["--search"],
        search,
        "TEXT",
        ~"suggest features of GeoNames whose name holds TEXT (any kind: streams, farms, parks ...), numbered; only places whose cells have been read can be found (the places you have ridden)",
      ),
      custom(
        Raw,
        ["--near"],
        "LAT,LON|PLACE|return",
        ~"suggest the features within 2 km of a position, of a place (a landmark, else the likeliest of the places that have the name, or it as a word or part of theirs, among those the names were loaded for), or of `return`, where your one selected ride turned round (its point furthest from the start); nearest first, numbered (the names for that area are fetched if need be)",
        body = (
          block:
            p.near = parsePoint(value)
            if p.near.isNone:
              return refuse(
                ~"`--near` is a position as LAT,LON in degrees, a place's name or `return` (not '{value}')"
              )
            fine
        ),
      ),
      custom(
        Raw,
        ["--add"],
        "NAME",
        ~"make a landmark called NAME, at the position of suggestion N (`--pick N`, from the same `--search` or `--near`) or at a position you give (`--at LAT,LON`); its circle has the radius of `--size` (100m to 20km; default 1km)",
        body = (p.name = value; fine),
      ),
      custom(
        Raw,
        ["--pick"],
        "N",
        ~"the number of the suggestion to make the landmark at",
        body = (
          block:
            try:
              p.pick = parseInt(value)
            except ValueError:
              return refuse(~"`--pick` is the number of a suggestion (not '{value}')")
            if p.pick < 1:
              return refuse(~"`--pick` is the number of a suggestion, from 1")
            fine
        ),
      ),
      custom(
        Raw,
        ["--at"],
        "LAT,LON|PLACE|return",
        ~"the position of the landmark, if not at a suggestion: a position, a place's name or `return` (as `--near`)",
        body = (
          block:
            p.at = parsePoint(value)
            if p.at.isNone:
              return refuse(
                ~"`--at` is a position as LAT,LON in degrees, a place's name or `return` (not '{value}')"
              )
            fine
        ),
      ),
      custom(
        Raw,
        ["--size"],
        "DISTANCE",
        ~"the radius of the landmark's own circle, with its unit (`500m`, `1.5km`; a bare number is taken as metres, after asking)",
        body = (
          block:
            let d = parseDistance(value)
            if d.isNone:
              return valueIs(
                name, "a distance with its unit, more than 0 (`500m`, `1.5km`)", value
              )
            let size = sizeProblem(d.get.inMetres)
            if size.isSome:
              return refuse(~"{size.get}, not {value}")
            p.radiusM = d.get.inMetres
            fine
        ),
      )
        .withUnit("m"),
      flag(
        Raw,
        ["--rename"],
        rename,
        ~"then name again your rides that pass through the landmark's circle, the new one's or the deleted one's (as `nch activities --rename`)",
      ),
      custom(
        Raw,
        ["--delete"],
        "NAME",
        ~"delete the landmark (it asks first; `-y` answers yes)",
        completion = completesFrom(completeLandmarks),
        body = (p.name = value; fine),
      ),
      helpFlag(Raw),
    ],
  )

func finish(mode: LandmarkMode, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  case mode
  of lmList:
    parsedOk(Params(action: laList))
  of lmSearch:
    parsedOk(
      Params(action: laSearch, suggest: Suggest(kind: skSearch, text: raw.search))
    )
  of lmNear:
    parsedOk(Params(action: laNear, suggest: Suggest(kind: skNear, near: raw.near.get)))
  of lmAdd:
    let why = placeNameProblem(raw.name)
    if why.isSome:
      return problemWith[Params](plain(why.get))
    if raw.at.isSome:
      return parsedOk(
        Params(
          action: laAddAt,
          placed: PlacedLandmark(
            name: raw.name, at: raw.at.get, radiusM: raw.radiusM, rename: raw.rename
          ),
        )
      )
    let source =
      if raw.near.isSome:
        Suggest(kind: skNear, near: raw.near.get)
      else:
        Suggest(kind: skSearch, text: raw.search) # (the mode: one of the two)
    parsedOk(
      Params(
        action: laAddPicked,
        picked: PickedLandmark(
          name: raw.name,
          suggestions: source,
          pick: raw.pick,
          radiusM: raw.radiusM,
          rename: raw.rename,
        ),
      )
    )
  of lmDelete:
    parsedOk(
      Params(
        action: laDelete, deleted: DeletedLandmark(name: raw.name, rename: raw.rename)
      )
    )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes (`landmarkModes`).
  parseModes(args, landmarkSpec(), Raw(radiusM: defaultRadiusM), finish)
