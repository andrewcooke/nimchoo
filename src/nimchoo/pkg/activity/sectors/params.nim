## The command line of a kind's command (`nch climbs`), parsed: what every kind's has, and the kind's own criteria,
## actions and deleting, as its `SectorCommand` gives them.  Pure.  With no criteria it lists the kind's selection;
## criteria (or `--all`) search every one of the kind, and `--select` keeps what they find as the selection, as
## `nch activities` does.  `E` is the kind's own criteria (the climbs' categories and near copies), filled in by its own
## options; a kind with none has an empty object.

import std/[options, strformat, strutils, unicode]
import ../../../core/[ask, errors, globals, line, optdoc]
import ../../library/args/args
import ../../library/geo/position
import ../../library/near/near
import ../../library/ui/units
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../reference/names/landmarks
import ../../registry/subject/[sort, steps, values]
import ./[display, found, kinds, match, sorting]

{.push raises: [].}

type
  Raw*[E] = object ## what the options fill in
    help, auto, retire, unretire, retired, delete: bool
    ridden, invert: bool
    steps: Steps ## --all, --select, --also, --within
    rename: string
    ownAct: string ## the kind's own `ACTION` given, by its name
    names: seq[string]
    ends: seq[Ends]
    where: Where[Locus] ## `--from`, `--near`, `--radius`
    sortWords: seq[string] ## `--sort KEY...`, as typed
    values: seq[Value]
      ## the values of the kind (`subject/values`): a range option and a key of `--sort` each
    ranges: seq[ValueRange] ## the range options given, each once
    own*: E ## the kind's own criteria, which its options fill in
    command: SectorCommand[E]

  OwnAction* = object ## an `ACTION` of the kind's own (`--distinct`)
    name*: string ## its option
    help*: Line
    run*: proc(g: Globals, st: Session, ids: seq[int64]): int {.
      nimcall, raises: [StoreError]
    .} ## does it to the sectors found, says what it did, and gives the exit status

  DeleteAll* = object ## `--all --delete`, for a kind that has it
    help*: Line
    run*: proc(g: Globals, st: Session, yOrN: YesOrNo): int {.
      nimcall, raises: [StoreError]
    .} ## asks, deletes every one, says so, and gives the exit status

  NameOne* =
    proc(g: Globals, st: Session, id: int64): bool {.nimcall, raises: [StoreError].}
    ## names the one sector from the places near it (`--auto`): whether it could

  SectorCommand*[E] = object
    ## What a kind's command (`nch climbs`) has of its own: the rest is every kind's (`sectors/kindcommand`).
    kind*: SectorKind
    valuesOf*: proc(all: seq[Value]): seq[Value] {.nimcall, noSideEffect, raises: [].}
      ## its values, of all the subjects' (`subject/values`)
    defaultOrder*: Sorting ## the order of a search with no `--sort`
    riddenHelp*: Line ## of `--ridden`: what the selected rides did on them
    about*: Line ## the end of the usage's introduction: where they come from
    completeNames*: Completion ## the names of `--names`
    ownOptions*: seq[Opt[Raw[E]]] ## its own criteria, after the place's
    ownGiven*: proc(own: E): bool {.nimcall, noSideEffect, raises: [].}
      ## whether any of its own criteria is given
    conditions*: proc(st: Session, criteria: Criteria[E]): seq[Sql] {.
      nimcall, raises: [StoreError]
    .}
      ## its own criteria as conditions on `s` and `c` (`SectorKind.source`), which may depend on the others
      ## (`--retired`)
    used*: proc(own: E): seq[string] {.nimcall, noSideEffect, raises: [].}
      ## the values its own criteria use, which the list shows
    grouped*: proc(st: Session, own: E, ids: seq[int64]): Option[seq[seq[int64]]] {.
      nimcall, raises: [StoreError]
    .}
      ## those found, in groups shaded as one (the near copies), when no order is given; none: as they are
    actions*: seq[OwnAction]
    deleteAll*: Option[DeleteAll]
    nameOne*: NameOne

  SectorAction* = enum
    saList ## list them: the selection, or those the criteria find
    saAct ## do something to those the search finds (`ACTION`)
    saDeleteAll ## delete every one and start again

  ActKind* = enum ## what `ACTION` does to those found
    akRetire ## hide them from the searches
    akUnretire ## show them again
    akAuto ## forget their names, and name them again
    akRename ## give the one found a name
    akOwn ## one of the kind's own actions

  Act* = object
    case kind*: ActKind
    of akOwn:
      own*: OwnAction ## one of the kind's `actions`
    of akRename:
      newName*: string
    of akRetire, akUnretire, akAuto:
      discard

  Criteria*[E] = object
    ## which ones: each criterion given narrows them (all of them, with `--invert`, widen)
    sector*: SectorCriteria ## those every kind has
    own*: E ## the kind's own

  Listing*[E] = object ## what the command lists, and how
    search*: Search
    criteria*: Criteria[E]
      ## those of a search that has them (`seFound`); none given otherwise
    order*: Option[Sorting]
      ## `--sort`; none: the selection's own order when it is listed, else the default

  Params*[E] = object
    case action*: SectorAction
    of saList:
      list*: Listing[E]
    of saAct:
      act*: Act
      scope*: Listing[E]
        ## those to act on: the selection, those the criteria find, or every one
    of saDeleteAll:
      discard

  SectorMode = enum
    ## what the command line may be: each a line of the synopsis (`modes`); `smDelete` only for a kind that has it
    smSelection
    smFound
    smAll
    smAct
    smRename
    smDelete

type NoOwn* = object ## the criteria of a kind that has none of its own

func noneGiven(own: NoOwn): bool =
  false

proc noConditions(
    st: Session, criteria: Criteria[NoOwn]
): seq[Sql] {.nimcall, raises: [StoreError].} =
  @[]

func noneUsed(own: NoOwn): seq[string] =
  @[]

proc notGrouped(
    st: Session, own: NoOwn, ids: seq[int64]
): Option[seq[seq[int64]]] {.nimcall, raises: [StoreError].} =
  none(seq[seq[int64]])

func withoutOwn*(c: SectorCommand[NoOwn]): SectorCommand[NoOwn] =
  ## The command of a kind with no criteria of its own: `c`, with what is said of them filled in (none given, none used,
  ## no conditions, no groups).
  result = c
  result.ownGiven = noneGiven
  result.conditions = noConditions
  result.used = noneUsed
  result.grouped = notGrouped

func nameProblem*(s, things: string): Option[string] =
  ## What is wrong with `s` as the name of a sector of the kind called `things` ("climbs"); none if it can be one.
  let t = s.strip
  result = placeNameProblem(t)
  if result.isNone and endsWithSubscript(t):
    return some(
      &"a name cannot end in a subscript number: the program adds that itself when {things} share a name"
    )

proc takeNames[E](
    p: var Raw[E], name: string, values: seq[string]
): Problem {.nimcall.} =
  for v in values:
    if v.strip.len == 0:
      return refuse(~"`{name}` needs some text")
    p.names.add v.strip
  fine

proc takeValue[E](p: var Raw[E], name, text: string): Problem {.nimcall.} =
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

proc takeEnds[E](
    p: var Raw[E], name: string, values: seq[string]
): Problem {.nimcall.} =
  var at: seq[Position]
  for v in values:
    let position = parsePosition(v)
    if position.isNone:
      return refuse(~"cannot read the position '{v}' (use -33.42,-70.63)")
    at.add position.get
  if at.len == 0 or at.len mod 2 != 0:
    return refuse(
      ~"`{name}` takes two positions for each {p.command.kind.one}: its start, then its finish"
    )
  for k in countup(0, at.high, 2):
    p.ends.add (start: at[k], finish: at[k + 1])
  fine

proc takeRename[E](p: var Raw[E], name, value: string): Problem {.nimcall.} =
  p.rename = value.strip
  let why = nameProblem(value, p.command.kind.name)
  if why.isSome:
    return refuse(plain(why.get))
  fine

proc takeOwnAct[E](p: var Raw[E], name, value: string): Problem {.nimcall.} =
  p.ownAct = name
  fine

func words*[E](c: SectorCommand[E]): Words =
  ## How the kind's sectors are named in the steps that involve the selection.
  Words(
    things: c.kind.name,
    every: "every " & c.kind.one,
    selection: c.kind.name & " selection",
  )

func present[E](c: SectorCommand[E]): seq[SectorMode] =
  ## The modes of the kind's command: every one, but deleting for a kind that cannot be.
  for m in SectorMode:
    if m != smDelete or c.deleteAll.isSome:
      result.add m

func sectorModes[E](c: SectorCommand[E]): seq[Mode] =
  ## The lines of the synopsis, one for each of the modes `present`.
  let (things, one) = (c.kind.name, c.kind.one)
  for m in c.present:
    result.add(
      case m
      of smSelection:
        mode("[--sort KEY... [--select]]", ~"the {things} selection")
      of smFound:
        mode(
          "CRITERIA [--invert] [--within | --also] [--sort KEY...] [--select]",
          ~"the {things} the criteria find",
        )
      of smAll:
        mode("--all [--sort KEY...] [--select]", ~"every {one}")
      of smAct:
        mode("[CRITERIA [--invert] [--within] | --all] ACTION", ~"act on them")
      of smRename:
        mode("CRITERIA [--invert] [--within] --rename NEW", ~"name the one found")
      of smDelete:
        mode("--all --delete", ~"delete every {one}")
    )

func optional(o: OptDoc): string =
  ## How an option shows in the synopsis, as one that may be left out: `[--categories CAT...]`.
  "[" & o.names[0] & (if o.metavar.isSome: " " & o.metavar.get else: "") & "]"

func sectorPieces[E](c: SectorCommand[E], values: seq[Value]): seq[Piece] =
  ## The named parts of the modes: `CRITERIA` with the kind's own and its values' ranges, `ACTION` with its own.
  var criteria =
    "[--retired] [--names TEXT...] [--ends LAT,LON...] [--ridden] [PLACE [--radius DISTANCE]]"
  for o in c.ownOptions:
    criteria.add " " & o.doc.optional
  for v in values:
    criteria.add " " & v.synopsis
  var actions = "--retire | --unretire | --auto"
  for a in c.actions:
    actions.add " | " & a.name
  @[
    placePiece(false),
    piece("CRITERIA", criteria, ~"criteria"),
    piece("ACTION", actions, ~"what to do to them"),
  ]

func endsHelp(things, one: string): Line =
  ## The help of `--ends`.  Not in the generic `sectorSpec`: the markup there would be expanded where it is
  ## instantiated, which need not see `gateRadius`.
  ~"the {things} that start and finish at these positions, two for each {one}: its start, then its finish (the nearest within {int(gateRadius)}m of both).  It says which {one} whatever it is called, retired or not"

func sectorSpec*[E](c: SectorCommand[E], values: seq[Value]): Spec[Raw[E]] =
  ## The options of the kind's command, and its modes; the kind's
  ## own criteria follow the place's, and the range option of each value follows them.
  let (things, one) = (c.kind.name, c.kind.one)
  var actions: seq[Opt[Raw[E]]]
  for a in c.actions:
    actions.add described(
      Opt[Raw[E]](names: @[a.name], arity: aFlag, apply: takeOwnAct[E]),
      none(string),
      a.help,
      Completion(),
      Check(),
    )
  let ranges = block:
    var r: seq[Opt[Raw[E]]]
    for v in values:
      r.add rangeOption[Raw[E]](v, takeValue[E])
    r
  result = Spec[Raw[E]](
    modes: c.sectorModes,
    pieces: c.sectorPieces(values),
    opts:
      @[
        flag(
          Raw[E],
          ["--retired"],
          retired,
          ~"search the retired {things} (they are left out of every search, and of the selection, otherwise)",
        ),
        listOption[Raw[E]](
          ["--names"],
          takeNames[E],
          "TEXT...",
          ~"the {things} whose name holds any of the texts (case and accents do not matter; the number counts: `--names farellones₂`, which `--names \"farellones 2\"` also means).  It is an error if no {one} has a text",
          c.completeNames,
        ),
        listOption[Raw[E]](["--ends"], takeEnds[E], "LAT,LON...", endsHelp(things, one)),
        flag(Raw[E], ["--ridden"], ridden, c.riddenHelp),
      ] & nearOptions(Raw[E], where, "the " & things) & c.ownOptions & ranges &
      @[
        flag(
          Raw[E],
          ["--invert"],
          invert,
          ~"the {things} that the criteria do NOT find (all of them taken together)",
        ),
        sortOption(
          Raw[E],
          c.words,
          keysOf(values),
          c.defaultOrder[0].key.name,
          Completion(kind: ckWords, words: keyWords(values)),
        ),
      ] & stepOptions(Raw[E], c.words),
  )
  if c.deleteAll.isSome:
    result.opts.add flag(Raw[E], ["--delete"], delete, c.deleteAll.get.help)
  result.opts.add @[
    described(
      Opt[Raw[E]](names: @["--rename"], arity: aOne, apply: takeRename[E]),
      some("NEW"),
      ~"give the one {one} found the name NEW (any words; at most 60 characters; not ending in a subscript number, which the program adds when {things} share a name).  The name is kept: the program never changes it.  Several {things} may have the same name",
      Completion(),
      Check(),
    ),
    flag(
      Raw[E],
      ["--auto"],
      auto,
      ~"forget the names of the {things}; each is named again at once from the places near it (or by the next `nch {things}` if the names cannot be had)",
    ),
    flag(
      Raw[E],
      ["--retire"],
      retire,
      ~"hide the {things} from the searches, as a segment can be hidden on Strava.  Nothing is deleted: each keeps its efforts, still takes those of new rides, and keeps its number, so the gap shows",
    ),
    flag(
      Raw[E],
      ["--unretire"],
      unretire,
      ~"show the {things} again (found with `--retired`)",
    ),
  ]
  result.opts.add actions
  result.opts.add helpFlag(Raw[E])

func criteriaOf[E](raw: Raw[E]): Criteria[E] =
  ## The criteria given (none, with `--all`: every one).
  Criteria[E](
    sector: SectorCriteria(
      names: raw.names,
      ends: raw.ends,
      ridden: raw.ridden,
      start: raw.where.start,
      passes: raw.where.passes,
      radius: raw.where.radius,
      ranges: raw.ranges,
      retired: raw.retired,
      invert: raw.invert,
    ),
    own: raw.own,
  )

func given*[E](c: SectorCommand[E], criteria: Criteria[E]): bool =
  ## Whether any criterion is given (none: every one, `--all`).
  criteria.sector.given or c.ownGiven(criteria.own)

func actOf[E](c: SectorCommand[E], raw: Raw[E]): Act =
  ## The `ACTION` given (the modes let only one be).
  if raw.retire:
    return Act(kind: akRetire)
  if raw.unretire:
    return Act(kind: akUnretire)
  if raw.auto:
    return Act(kind: akAuto)
  if raw.rename.len > 0:
    return Act(kind: akRename, newName: raw.rename)
  for a in c.actions:
    if a.name == raw.ownAct:
      return Act(kind: akOwn, own: a)
  raiseAssert "an ACTION is given in the mode that acts"

func finish[E](mode: SectorMode, raw: Raw[E]): Parsed[Params[E]] =
  ## The parameters of the mode found (the modes say what goes together).
  let c = raw.command
  case mode
  of smAct, smRename:
    let criteria = criteriaOf(raw)
    parsedOk(
      Params[E](
        action: saAct,
        act: c.actOf(raw),
        scope:
          Listing[E](search: searchOf(raw.steps, c.given(criteria)), criteria: criteria),
      )
    )
  of smSelection, smFound, smAll:
    let criteria = criteriaOf(raw)
    if criteria.sector.retired and raw.steps.select:
      return problemWith[Params[E]](
        ~"`--retired` does not go with `--select` (a selection never holds a retired {c.kind.one})"
      )
    var order = none(Sorting)
    if raw.sortWords.len > 0:
      let keys = keysOf(raw.values)
      order = sortingOf(keys, raw.sortWords)
      if order.isNone:
        return problemWith[Params[E]](sortProblem(keys, raw.sortWords))
    parsedOk(
      Params[E](
        action: saList,
        list: Listing[E](
          search: searchOf(raw.steps, c.given(criteria)),
          criteria: criteria,
          order: order,
        ),
      )
    )
  of smDelete:
    parsedOk(Params[E](action: saDeleteAll))

proc parseArgs*[E](
    c: SectorCommand[E], args: seq[string], values: seq[Value]
): Parsed[Params[E]] =
  ## The command line, in one of the kind's modes, with the range options and the keys of its `values`.
  parseModes(
    args, c.sectorSpec(values), Raw[E](command: c, values: values), finish[E], c.present
  )
