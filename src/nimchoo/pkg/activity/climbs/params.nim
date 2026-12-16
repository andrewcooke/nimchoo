## The command line of `nch climbs`, parsed.  Pure.  With no criteria it lists the climbs selection; criteria (or `--all`)
## search every climb, and `--select` keeps what they find as the selection, as `nch activities` does.

import std/[math, options, strformat, strutils, unicode]
import ../../library/args/args
import ../../library/near/near
import ../../library/ui/units
import ../../reference/names/landmarks
import ../../registry/subject/[sort, steps, values]
import ../sectors/[display, found, match, overlap, sorting]
import ./[completion, detect]

{.push raises: [].}

type
  ClimbAction* = enum
    caList ## list climbs: the selection, or those the criteria find
    caAct ## do something to the climbs the search finds (`ACTION`)
    caEdit ## change one climb
    caDeleteAll ## delete every climb and start again

  Act* = enum ## what `ACTION` does to the climbs found
    acRetire ## hide them from the searches
    acUnretire ## show them again
    acDistinct ## mark the near copies among them as not duplicates

  Attempts* = object ## how a list of climbs shows the attempts
    verbose*: bool ## list the attempts under each climb
    everyone*: bool ## the people's best times instead of the user's own attempts

  ClimbCriteria* = object
    ## which climbs: each criterion given narrows them (all of them, with `--invert`, widen)
    names*: seq[string] ## whose name holds any of these texts
    ridden*: bool ## that the selected activities went up
    start*: Option[Locus] ## that start near a point (`--from`)
    passes*: Option[Locus] ## whose line passes near a point (`--near`)
    radius*: Option[Distance] ## `--radius` (none: each its default)
    categories*: seq[string] ## of these categories (`categoryNames`)
    ranges*: seq[ValueRange] ## whose values are in these ranges (`--gain 100m..`)
    duplicates*: bool ## that are near copies of another (`overlap.nearCopies`)
    retired*: bool ## search the retired climbs (else those not retired)
    invert*: bool ## those the others do NOT find

  Listing* = object ## what `nch climbs` lists, and how
    attempts*: Attempts
    search*: Search
    criteria*: ClimbCriteria
      ## those of a search that has them (`seFound`); none given otherwise
    order*: Option[Sorting]
      ## `--sort`; none: the selection's own order when it is listed, else the default

  ChangeKind* = enum
    ckRename
    ckAuto

  Change* = object ## the one thing to do to a climb
    case kind*: ChangeKind
    of ckRename:
      newName*: string
    of ckAuto:
      discard

  Edit* = object
    climb*: string ## as `nch climbs --all` shows it ("Morro La Cabra₁")
    change*: Change

  Params* = object
    case action*: ClimbAction
    of caList:
      list*: Listing
    of caAct:
      act*: Act
      scope*: Listing
        ## the climbs to act on: the selection, those the criteria find, or every one
    of caEdit:
      edit*: Edit
    of caDeleteAll:
      discard

  ClimbMode = enum
    ## what the command line may be: each a line of the synopsis (`modes`)
    cmSelection
    cmFound
    cmAll
    cmAct
    cmDelete
    cmEdit

  Raw = object ## what the options fill in
    help, auto, retire, unretire, notCopies, retired, duplicates, delete: bool
    verbose, everyone, ridden, invert: bool
    steps: Steps ## --all, --select, --also, --within
    name, rename: string
    names, categories: seq[string]
    where: Where[Locus] ## `--from`, `--near`, `--radius`
    sortWords: seq[string] ## `--sort KEY...`, as typed
    values: seq[Value]
      ## the values of the climbs (`subject/values`): a range option and a key of `--sort` each
    ranges: seq[ValueRange] ## the range options given, each once

func nameProblem*(s: string): Option[string] =
  ## What is wrong with `s` as the name of a climb; none if it can be one.
  let t = s.strip
  result = placeNameProblem(t)
  if result.isNone and endsWithSubscript(t):
    return some(
      "a name cannot end in a subscript number: the program adds that itself when climbs share a name"
    )

proc takeNames(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  for v in values:
    if v.strip.len == 0:
      return refuse(~"`{name}` needs some text")
    p.names.add v.strip
  fine

proc takeCategories(
    p: var Raw, name: string, values: seq[string]
): Problem {.nimcall.} =
  for v in values:
    let c = v.strip.toUpperAscii
    if c notin categoryNames:
      return refuse(~"'{v}' is not a category (they are {categoryNames.join(\" \")})")
    p.categories.add c
  fine

proc takeValue(p: var Raw, name, text: string): Problem {.nimcall.} =
  ## A value's range option (`--gain 100m..`): given again, the last counts.
  let v = p.values.named(name)
  var spread: Option[Spread]
  let why = takeSpread(v, text, spread)
  if spread.isSome:
    for r in p.ranges.mitems:
      if r.value.name == v.name:
        r.spread = spread.get
        return why
    p.ranges.add ValueRange(value: v, spread: spread.get)
  why

const words* =
  Words(things: "climbs", every: "every climb", selection: "climbs selection")
  ## how the climbs are named in the steps that involve the selection

func climbModes(): seq[Mode] =
  ## The modes, one for each `ClimbMode`.
  @[
    cmSelection:
      mode("[--sort KEY... [--select]] [-v] [--everyone]", ~"the climbs selection"),
    cmFound: mode(
      "CRITERIA [--invert] [--within | --also] [--sort KEY...] [--select] [-v] [--everyone]",
      ~"the climbs the criteria find",
    ),
    cmAll: mode("--all [--sort KEY...] [--select] [-v] [--everyone]", ~"every climb"),
    cmAct: mode("[CRITERIA [--invert] [--within] | --all] ACTION", ~"act on them"),
    cmDelete: mode("--all --delete", ~"delete every climb"),
    cmEdit: mode("--edit NAME (--rename NEW | --auto)", ~"change one climb"),
  ]

func climbPieces(values: seq[Value]): seq[Piece] =
  var ranges = ""
  for v in values:
    ranges.add " " & v.synopsis
  @[
    placePiece(false),
    piece(
      "CRITERIA",
      "[--duplicates] [--retired] [--names TEXT...] [--ridden] [PLACE [--radius DISTANCE]] [--categories CAT...]" &
        ranges,
      ~"criteria",
    ),
    piece("ACTION", "--retire | --unretire | --distinct", ~"what to do to them"),
  ]

func climbSpec*(values: seq[Value]): Spec[Raw] =
  ## The options of `nch climbs`, and its modes: the options that change a climb go under `--edit`; the range option of
  ## each value follows `--categories`.
  result = Spec[Raw](
    modes: climbModes(),
    pieces: climbPieces(values),
    opts:
      @[
        flag(
          Raw,
          ["--duplicates"],
          duplicates,
          ~"the climbs that are nearly the same as another (more than {int(round((1 - nearCopyLimit) * 100))}% of each lies within {int(gateRadius)}m of the other): a ride that stops a little short of a climb's top makes a climb of its own",
        ),
        flag(
          Raw,
          ["--retired"],
          retired,
          ~"search the retired climbs (they are left out of every search, and of the selection, otherwise)",
        ),
        listOption[Raw](
          ["--names"],
          takeNames,
          "TEXT...",
          ~"the climbs whose name holds any of the texts (case and accents do not matter; the number counts: `--names farellones₂`, which `--names \"farellones 2\"` also means).  It is an error if no climb has a text",
        ),
        flag(
          Raw,
          ["--ridden"],
          ridden,
          ~"the climbs that the selected activities went up (see `nch activities --select`)",
        ),
        listOption[Raw](
          ["--categories"],
          takeCategories,
          "CAT...",
          ~"the climbs of these categories ({categoryNames.join(\" \")}, by the height gained)",
        ),
        flag(
          Raw,
          ["--invert"],
          invert,
          ~"the climbs that the criteria do NOT find (all of them taken together)",
        ),
        sortOption(
          Raw,
          words,
          keysOf(values),
          "gain",
          Completion(kind: ckWords, words: keyWords(values)),
        ),
      ] & stepOptions(Raw, words) &
      @[
        flag(
          Raw,
          ["-v", "--verbose"],
          verbose,
          ~"list the attempts under each climb, the fastest first, each with its rank (those of the selected rides in the selection's colour)",
        ),
        flag(
          Raw,
          ["--everyone"],
          everyone,
          ~"the people instead of your attempts: how many have ridden each climb, the fastest and who, and where your best time comes among everyone's best times (\"4 of 6\"); with `-v` each person's best.  (The personal rank and this one are never shown together.)",
        ),
        flag(
          Raw,
          ["--delete"],
          delete,
          ~"(with `--all`) delete every climb found, with the efforts on them (of every user), and start again: the next `nch climbs` works them out again from the rides.  Names given by hand are lost (the message says how many).  It asks first (`-y` answers yes).  The climbs are never deleted one at a time: `--retire` hides them",
        ),
        custom(
          Raw,
          ["--edit"],
          "NAME",
          ~"change that climb, with one of the following.  NAME is a climb's name as `--all` shows it, its number included where several share a name: \"Morro La Cabra₁\" (\"Morro La Cabra 1\" and \"Morro La Cabra1\" do as well).  The number is kept: it never changes",
          completion = completesFrom(completeClimbNames),
          body = (
            block:
              if value.strip.len == 0:
                return refuse(
                  ~"`{name}` needs the name of a climb, as `nch climbs --all` shows it"
                )
              p.name = value
              fine
          ),
        ),
        custom(
          Raw,
          ["--rename"],
          "NEW",
          ~"give it the name NEW (any words; at most 60 characters; not ending in a subscript number, which the program adds when climbs share a name).  The name is kept: the program never changes it.  Several climbs may have the same name",
          body = (
            block:
              p.rename = value.strip
              let why = nameProblem(value)
              if why.isSome:
                return refuse(plain(why.get))
              fine
          ),
        ),
        flag(
          Raw,
          ["--auto"],
          auto,
          ~"forget the name; it is named again at once from the places near it (or by the next `nch climbs` if the names cannot be had)",
        ),
        flag(
          Raw,
          ["--retire"],
          retire,
          ~"hide the climbs from the searches, as a segment can be hidden on Strava.  Nothing is deleted: each keeps its efforts, still takes those of new rides, and keeps its number, so the gap shows",
        ),
        flag(
          Raw,
          ["--unretire"],
          unretire,
          ~"show the climbs again (found with `--retired`)",
        ),
        flag(
          Raw,
          ["--distinct"],
          notCopies,
          ~"mark the near copies among the climbs as not duplicates (two roads close together): `--duplicates` no longer finds them.  Lost when the climbs are worked out again",
        ),
        helpFlag(Raw),
      ],
  )
  var at = 0 # (the place options go before --categories)
  while at < result.opts.len and "--categories" notin result.opts[at].names:
    inc at
  for k, o in nearOptions(Raw, where, "the climbs"):
    result.opts.insert(o, at + k)
  var ranged = at # (the values' after --categories)
  while ranged < result.opts.len and "--categories" notin result.opts[ranged].names:
    inc ranged
  for k, v in values:
    result.opts.insert(rangeOption[Raw](v, takeValue), ranged + 1 + k)

func sectorCriteria*(c: ClimbCriteria): SectorCriteria =
  ## The criteria every kind of sector has (`sectors/found`); the categories and the near copies are the climbs' own.
  SectorCriteria(
    names: c.names,
    ridden: c.ridden,
    start: c.start,
    passes: c.passes,
    radius: c.radius,
    ranges: c.ranges,
    retired: c.retired,
    invert: c.invert,
  )

func given*(c: ClimbCriteria): bool =
  ## Whether any criterion is given (none: every climb, `--all`).
  c.duplicates or c.categories.len > 0 or c.sectorCriteria.given

func criteriaOf(raw: Raw): ClimbCriteria =
  ## The criteria given (none, with `--all`: every climb).
  ClimbCriteria(
    names: raw.names,
    ridden: raw.ridden,
    start: raw.where.start,
    passes: raw.where.passes,
    radius: raw.where.radius,
    categories: raw.categories,
    ranges: raw.ranges,
    duplicates: raw.duplicates,
    retired: raw.retired,
    invert: raw.invert,
  )

func finish(mode: ClimbMode, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found (the modes say what goes together).
  let attempts = Attempts(verbose: raw.verbose, everyone: raw.everyone)
  case mode
  of cmAct:
    let criteria = criteriaOf(raw)
    parsedOk(
      Params(
        action: caAct,
        act: (
          if raw.retire:
            acRetire
          elif raw.unretire:
            acUnretire
          else:
            acDistinct
        ),
        scope: Listing(search: searchOf(raw.steps, criteria.given), criteria: criteria),
      )
    )
  of cmSelection, cmFound, cmAll:
    let criteria = criteriaOf(raw)
    if criteria.retired and raw.steps.select:
      return problemWith[Params](
        ~"`--retired` does not go with `--select` (a selection never holds a retired climb)"
      )
    var order = none(Sorting)
    if raw.sortWords.len > 0:
      let keys = keysOf(raw.values)
      order = sortingOf(keys, raw.sortWords)
      if order.isNone:
        return problemWith[Params](sortProblem(keys, raw.sortWords))
    parsedOk(
      Params(
        action: caList,
        list: Listing(
          attempts: attempts,
          search: searchOf(raw.steps, criteria.given),
          criteria: criteria,
          order: order,
        ),
      )
    )
  of cmDelete:
    parsedOk(Params(action: caDeleteAll))
  of cmEdit:
    let change =
      if raw.rename.len > 0:
        Change(kind: ckRename, newName: raw.rename)
      else:
        Change(kind: ckAuto)
    parsedOk(Params(action: caEdit, edit: Edit(climb: raw.name, change: change)))

proc parseArgs*(args: seq[string], values: seq[Value]): Parsed[Params] =
  ## The command line, in one of the modes (`climbModes`), with the range options and the keys of the climbs' `values`.
  parseModes(args, climbSpec(values), Raw(values: values), finish)
