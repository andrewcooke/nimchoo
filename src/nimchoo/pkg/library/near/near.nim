## `--from`, `--near` and `--radius`: the reading of a point, the radius and the options that give them.  Pure.
##
## The commands that search by place keep a `Where` while the options are read (`nearOptions` makes the three options,
## working on a field of the command's builder), and turn it into their criteria in `finish`.

import std/[options, strformat, strutils]
import ../args/args
import ../geo/position
import ../ui/units

{.push raises: [].}

type
  LocusKind* = enum
    loPoint
    loName ## a place by its name, found when the command runs (`names/places`)

  Locus* = object
    ## a point, or a place by its name: what `--from`, `--near` (and `landmarks --at`) say
    case kind*: LocusKind
    of loPoint:
      at*: Position
    of loName:
      name*: string ## as given

  SpotKind* = enum
    spLocus
    spLatest ## where the latest activity started
    spPrevious ## where the previous one started

  Spot* = object
    ## a point as `--from` and `--near` read it where `latest` and `previous` may be given (activities)
    case kind*: SpotKind
    of spLocus:
      locus*: Locus
    of spLatest, spPrevious:
      discard

  Where*[S] = object
    ## What `--from`, `--near` and `--radius` said: `S` is `Spot` where `latest` and `previous` may be given, else
    ## `Locus`.
    start*: Option[S] ## `--from`
    passes*: Option[S] ## `--near`
    radius*: Option[Distance] ## `--radius` (none: each its default)

func `==`*(a, b: Locus): bool =
  ## The same point, or the same name (a variant has no `==` of its own).
  a.kind == b.kind and (
    case a.kind
    of loPoint: a.at == b.at
    of loName: a.name == b.name
  )

func `==`*(a, b: Spot): bool =
  a.kind == b.kind and (a.kind != spLocus or a.locus == b.locus)

func given*[S](w: Where[S]): bool =
  ## Whether any of the three was given.
  w.start.isSome or w.passes.isSome or w.radius.isSome

const
  defaultStartRadius* = Distance(10_000.0) ## the radius of `--from`: a start within this
  defaultPassRadius* = Distance(1_000.0)
    ## the radius of `--near`: a route that comes this close has passed

func startKm*(radius: Option[Distance]): float =
  ## The radius of `--from`, in kilometres.
  radius.get(defaultStartRadius).inKm

func passKm*(radius: Option[Distance]): float =
  ## The radius of `--near`, in kilometres.
  radius.get(defaultPassRadius).inKm

func parseLocus*(v: string): Option[Locus] =
  ## `LAT,LON` or a place's name.  What is only numbers (digits, signs, points, commas and spaces), or starts as a
  ## number and has a comma, is a position written wrongly, not a name: none.  ("25 de Mayo" is a name; "1x,2" is not.)
  let pos = parsePosition(v)
  if pos.isSome:
    return some(Locus(kind: loPoint, at: pos.get))
  let t = v.strip
  let numeric = {'0' .. '9', '-', '+', '.'}
  if t.len == 0 or t.allCharsInSet(numeric + {',', ' '}) or
      (t[0] in numeric and ',' in t):
    return
  some(Locus(kind: loName, name: t))

func parseSpot*(v: string): Option[Spot] =
  ## `latest` or `previous` (any case), or what `parseLocus` reads.
  if v.toLowerAscii == "latest":
    return some(Spot(kind: spLatest))
  if v.toLowerAscii == "previous":
    return some(Spot(kind: spPrevious))
  let l = parseLocus(v)
  if l.isSome:
    return some(Spot(kind: spLocus, locus: l.get))

func spotHelp*(references: bool): string =
  ## What may be typed for a point, for a problem.
  if references:
    "use -33.42,-70.63, a place's name, latest or previous"
  else:
    "use -33.42,-70.63 or a place's name"

func parsedAs(v: string, _: typedesc[Spot]): Option[Spot] =
  parseSpot(v)

func parsedAs(v: string, _: typedesc[Locus]): Option[Locus] =
  parseLocus(v)

func unreadable(v: string, references: bool): Line =
  ## The refusal of a position that cannot be read.  Not in the generic `takeSpot`: the markup there would be expanded
  ## where it is instantiated, which need not see `spotHelp`.
  ~"cannot read the position '{v}' ({spotHelp(references)})"

func takeSpot[S](w: var Where[S], v: string, passes: bool): Problem =
  ## `--from SPOT` (where the thing starts), `--near SPOT` (a point its route passes).
  let spot = parsedAs(v, S)
  if spot.isNone:
    return refuse(unreadable(v, S is Spot))
  if passes:
    w.passes = spot
  else:
    w.start = spot
  fine

func takeRadius*[S](w: var Where[S], v: string): Problem =
  ## `--radius DISTANCE`: more than zero, with its unit.
  let r = parseDistance(v)
  if r.isNone:
    return refuse(
      ~"cannot read the radius '{v}' (a distance more than 0, with its unit: `3km` or `500m`)"
    )
  w.radius = r
  fine

func settle*(w: var Where[Spot]) =
  ## `--radius` alone means `--from latest` (the activities, whose modes allow it alone: elsewhere they refuse it).
  if w.radius.isSome and w.start.isNone and w.passes.isNone:
    w.start = some(Spot(kind: spLatest))

func nearHelp*(thing: string, references: bool): array[3, Line] =
  ## The help of `--from`, `--near` and `--radius`.  `thing` is what is searched ("activities", "the climbs"); with
  ## `references`, `latest` and `previous` may be given for a point.
  let startKm = defaultStartRadius.inKm
  let passKm = defaultPassRadius.inKm
  let latest =
    if references:
      ~"; `--from latest`: of where the latest activity started (or \"previous\")"
    else:
      @[]
  let latestToo =
    if references:
      ~", or of where the latest activity started (or \"previous\")"
    else:
      @[]
  let alone =
    if references:
      ~"; on its own it means `--from latest`"
    else:
      @[]
  [
    ~"{thing} that start within the radius (default: {startKm:g}km) of the point; or of a place, by its name, or a word or part of it (`--from providencia`: of the places it may mean, the first the search finds something near, as the steps above say)" &
      latest,
    ~"{thing} whose route or line passes within the radius (default: {passKm:g}km) of the point, or of a place (as `--from`: `--near farellones`)" &
      latestToo,
    ~"the radius for `--from` and `--near`, with its unit (`3km`, `500m`; a bare number is taken as km, after asking)" &
      alone,
  ]

func radiusText*(km: float): string =
  ## "10km", "1.5km", "500m": under a kilometre in metres, as it would be typed.
  if km < 1.0:
    plainNumber(km * 1000) & "m"
  else:
    plainNumber(km) & "km"

func nearNote*(passes: bool, lat, lon: float, said: string, km: float): string =
  ## The note of a search near a point: "starting near -33.4362,-70.6090 (Santiago), within 10km" (`--from`; "passing
  ## near", `--near`); `said` is how the point was chosen ("" for a point as given).
  let what = if passes: "passing near" else: "starting near"
  let why =
    if said.len > 0:
      fmt" ({said})"
    else:
      ""
  fmt"{what} {positionText((lon: lon, lat: lat))}{why}, within {radiusText(km)}"

func pointMetavar(references: bool): string =
  if references: "LAT,LON|PLACE|latest" else: "LAT,LON|PLACE"

func placesStep*(): Line =
  ## The step of a search's usage that lists the places a name in `--from` or `--near` may mean (`names/places.nim`
  ## finds them).
  ~"if `--from` or `--near` gives a place's name, list the places it may mean: those with that name, then those with it as a word of their name, then those with it anywhere in their name; each group the likeliest first (your landmarks, then towns, the biggest first)."

func eachPlaceStep*(things, leave: string): Line =
  ## The step that tries those places in turn: `leave` says what the steps inside it do ("steps 6 to 8 leave", from
  ## `subject/steps.leave`), `things` what they find ("activities").
  ~"for each of those places in turn, until {leave} at least one of the {things} (once, if there is no name; if no place does, the first is taken, and a note says so; two names are chosen one at a time, in the order given):"

func placePiece*(references: bool): Piece =
  ## The piece `PLACE` of a command's modes (`core/modes`): `--from` and `--near`, either or both.  `--radius` is the
  ## command's to place: with them (`[PLACE [--radius DISTANCE]]`), or alone too where it means `--from latest`.
  let m = pointMetavar(references)
  piece("PLACE", "[--from " & m & "] [--near " & m & "]", ~"`--from` or `--near`")

template nearOptions*(P: typedesc, field: untyped, thing: string): seq[Opt[P]] =
  ## The three options on the field `field` (a `Where`) of the builder `P`; `latest` and `previous` are offered when it
  ## is a `Where[Spot]`.
  block:
    const references = typeof(default(P).field) is Where[Spot]
    let texts = nearHelp(thing, references)
    @[
      custom(
        P,
        ["--from"],
        pointMetavar(references),
        texts[0],
        body = takeSpot(p.field, value, false),
      ),
      custom(
        P,
        ["--near"],
        pointMetavar(references),
        texts[1],
        body = takeSpot(p.field, value, true),
      ),
      custom(P, ["--radius"], "DISTANCE", texts[2], body = takeRadius(p.field, value))
        .withUnit("km"),
    ]
