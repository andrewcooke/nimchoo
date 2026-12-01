## `--from`, `--near` and `--radius`: the reading of a point, the radius and the options that give them.  Pure.
##
## The commands that search by place keep a `Where` while the options are read (`nearOptions` makes the three options, working
## on a field of the command's builder), and turn it into their criteria in `finish`.

import std/[options, strformat, strutils]
import ../geo/position
import ../ui/units
import ../util/args/args

{.push raises: [].}

type
  NearKind* = enum
    nkNone
    nkPoint
    nkPlace ## a place by its name, found when the command runs (`names/places`)
    nkLatest
    nkPrevious

  Spot* = object ## a point as given to `--from` or `--near`
    kind*: NearKind
    lat*, lon*: float ## for nkPoint
    place*: string ## for nkPlace: the name as given

  Where* = object ## what `--from`, `--near` and `--radius` said
    start*: Spot ## `--from`
    passes*: Spot ## `--near`
    radius*: Option[Distance] ## `--radius` (none: each its default)
    given*: bool ## one of the three was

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

func parseSpot*(v: string, references: bool): Option[Spot] =
  ## `LAT,LON` or a place's name; with `references`, `latest` or `previous` too (any case).  What looks like a number is a
  ## position written wrongly, not a name: none.
  if references and v.toLowerAscii == "latest":
    return some(Spot(kind: nkLatest))
  if references and v.toLowerAscii == "previous":
    return some(Spot(kind: nkPrevious))
  let pos = parsePosition(v)
  if pos.isSome:
    return some(Spot(kind: nkPoint, lat: pos.get.lat, lon: pos.get.lon))
  if v.strip.len > 0 and v[0] notin {'0' .. '9', '-', '+', '.'}:
    return some(Spot(kind: nkPlace, place: v.strip))
  none(Spot)

func spotHelp*(references: bool): string =
  ## What may be typed for a point, for a problem.
  if references:
    "use 38.72,-9.14, a place's name, latest or previous"
  else:
    "use -33.42,-70.63 or a place's name"

func takeSpot(w: var Where, v: string, passes, references: bool): Problem =
  ## `--from SPOT` (where the thing starts), `--near SPOT` (a point its route passes).
  w.given = true
  let spot = parseSpot(v, references)
  if spot.isNone:
    return refuse(~"cannot read the position '{v}' ({spotHelp(references)})")
  if passes:
    w.passes = spot.get
  else:
    w.start = spot.get
  fine

func takeRadius*(w: var Where, v: string): Problem =
  ## `--radius DISTANCE`: more than zero, with its unit.
  w.given = true
  let r = parseDistance(v)
  if r.isNone:
    return refuse(
      ~"cannot read the radius '{v}' (a distance more than 0, with its unit: `3km` or `500m`)"
    )
  w.radius = r
  fine

func settle*(w: var Where) =
  ## `--radius` alone means `--from latest` (the activities, whose modes allow it alone: elsewhere they refuse it).
  if w.radius.isSome and w.start.kind == nkNone and w.passes.kind == nkNone:
    w.start = Spot(kind: nkLatest)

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
  ## The step of a search's usage that lists the places a name in `--from` or `--near` may mean (`names/places.nim` finds
  ## them).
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

template nearOptions*(
    P: typedesc, field: untyped, thing: string, references: bool
): seq[Opt[P]] =
  ## The three options on the field `field` (a `Where`) of the builder `P`.
  block:
    let texts = nearHelp(thing, references)
    @[
      custom(
        P,
        ["--from"],
        true,
        pointMetavar(references),
        texts[0],
        body = takeSpot(p.field, value, false, references),
      ),
      custom(
        P,
        ["--near"],
        true,
        pointMetavar(references),
        texts[1],
        body = takeSpot(p.field, value, true, references),
      ),
      custom(
        P, ["--radius"], true, "DISTANCE", texts[2], body = takeRadius(p.field, value)
      )
        .withUnit("km"),
    ]
