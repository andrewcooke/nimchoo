## What `nch activities` is asked for: the command line parsed into a `Request` (`request.nim`), and the resolved filters
## turned into SQL.  Pure: no database, no clock, no terminal (the time zone is a parameter), so all of it is tested directly.

import std/[algorithm, math, options, strutils, times]
import ../../../core/ids
import ../../library/args/args
import ../../library/fold/fold
import ../../library/near/near
import ../../resource/db/[distance, sqltext]
import ../../spine/importer/[describe, passes, retired]
import ../../spine/selection/selection
import ../../registry/subject/[sort, steps, values]
import ../tags/tag
import ./[completion, criterion, request, sorting]
export criterion, near, request, values

{.push raises: [].}

func clockOf(zone: Timezone): Clock =
  ## How SQLite reads a time in `zone`, the computer's (`local()`) or UTC (the tests'); no other is given.
  {.cast(noSideEffect).}:
    if zone == utc():
      ckUtc
    else:
      doAssert zone == local(), "a time zone that is neither the computer's nor UTC"
      ckLocal

type
  Collected = object
    ## The criteria as the options give them, one field to each (`finish` makes the `Filter`s of them).
    names: Listed
    starts: seq[ClockSpan] ## --starts, in the order given, each once
    paths: seq[string]
    tags: seq[TagPattern]
    contributed: seq[Contributed]
    ranges: seq[ValueRange] ## the range options of the values (`--distance`), each once
    gps: Option[Gps]
    duplicates: bool ## --duplicates

  ListState = object
    ## What the options of `nch activities` fill in as they are read (`finish` makes the `Request` of it).
    c: Collected
    steps: Steps ## --all, --select, --also, --within
    verbose, invert: bool
    retired: bool ## `--retired`
    acting: ActionKind
      ## `--delete`, `--retire`, `--unretire` (the mode says whether one was given)
    first, last: Option[int] ## `--first N`, `--last N`
    sortWords: seq[string] ## `--sort KEY...`, as typed
    help: bool
    zone: Timezone
    offered: seq[Criterion] ## the criteria other packages offer
    values: seq[Value]
      ## the values of the activities (`subject/values`): a range option and a key of `--sort` each
    where: Where[Spot] ## --from, --near and --radius
    criteriaGiven: bool ## some option other than those that say what to display

func takeCount(p: var ListState, name, value: string, last: bool): Problem =
  ## --first N, -n N, --last N.
  var n = 0
  if not parseIntIn(value, 1, high(int), n):
    return refuse(~"`{name}` needs a number of activities, 1 or more (not '{value}')")
  p.criteriaGiven = true
  if last:
    p.last = some(n)
  else:
    p.first = some(n)
  fine

func splitNames(values: seq[string], lower: bool): seq[string] =
  ## The names given, one to a word (a comma is part of a name).
  for v in values:
    if v.len > 0:
      result.add (if lower: v.toLowerAscii else: v)

func takeReferent(l: var Listed, value: string): bool =
  ## A word that is `latest` or `previous` goes to the reference, another is a value; true if it would be the second
  ## reference (they cannot be used together).
  if value.toLowerAscii == "none":
    l.none = true
    return false
  let r = parseReferent(value)
  if r.isNone:
    l.values.add value
    return false
  if l.refers.isSome and l.refers != r:
    return true
  l.refers = r
  false

proc takeTexts(
    p: var ListState, name: string, values: seq[string], listed: var Listed
): Problem =
  p.criteriaGiven = true
  var found: seq[string]
  for v in values:
    if v.strip.len > 0:
      found.add v.strip
  if found.len == 0:
    return refuse(~"`{name}` needs some text")
  for t in found:
    if takeReferent(listed, t):
      return refuse(~"`{name}`: latest and previous cannot be used together")
  fine

proc takeNames(
    p: var ListState, name: string, values: seq[string]
): Problem {.nimcall.} =
  takeTexts(p, name, values, p.c.names)

proc takeStarts(
    p: var ListState, name: string, values: seq[string]
): Problem {.nimcall.} =
  ## --starts TIME...: when the activities started (`starts.nim`).
  p.criteriaGiven = true
  for v in values:
    let t = v.strip
    if t.len == 0:
      continue
    let span = parseClockSpan(t)
    if span.isNone:
      if isMixed(t):
        return refuse(
          ~"`{name}` '{t}' has a date at one end and a time of day at the other: a range is of dates, or of times of day"
        )
      if isBackwards(t):
        return refuse(~"`{name}` '{t}' is backwards: its first date is after its last")
      return refuse(
        ~"`{name}` takes a date or a time, as 2025, 2025-11, 2025-11-03, 2025-11-03T09:30 or 14:00, or a range of them, 2025-11-01..2025-11-15 (not '{t}')"
      )
    if span.get notin p.c.starts:
      p.c.starts.add span.get
  if p.c.starts.len == 0:
    return refuse(~"`{name}` needs a date or a time, like 2025-11-03")
  fine

proc takePaths(
    p: var ListState, name: string, values: seq[string]
): Problem {.nimcall.} =
  p.criteriaGiven = true
  for v in values:
    if v.strip.len > 0:
      p.c.paths.add v.strip
  if p.c.paths.len == 0:
    return refuse(~"`{name}` needs some text")
  fine

proc takeTags(
    p: var ListState, name: string, values: seq[string]
): Problem {.nimcall.} =
  ## --tags: patterns of tags, each with `*` for anything.
  p.criteriaGiven = true
  for v in values:
    let r = parsePattern(v)
    if r.problem.isSome:
      return refuse(~"`{name}`: {r.problem.get}")
    p.c.tags.add r.pattern.get
  fine

proc takeContributed(
    p: var ListState, name: string, values: seq[string]
): Problem {.nimcall.} =
  ## An option that another package offers: the words are kept for it to resolve.
  p.criteriaGiven = true
  for o in p.offered:
    if name in o.doc.names:
      for c in p.c.contributed.mitems:
        if c.option == o.doc.names[0]:
          c.values.add values
          return fine
      p.c.contributed.add Contributed(
        option: o.doc.names[0], values: values, tables: o.tables, resolve: o.resolve
      )
      return fine
  raiseAssert name & " is an option of the spec, which has just the offered ones"

func contributedOption(o: Criterion): Opt[ListState] =
  ## The option of an offered criterion, as the parser has them.
  result = Opt[ListState](
    names: o.doc.names,
    arity: o.doc.arity,
    applyList: takeContributed,
    apply: proc(
        p: var ListState, name, value: string
    ): Problem {.nimcall, raises: [].} =
      takeContributed(p, name, (if value.len > 0: @[value] else: @[])),
    metavar: o.doc.metavar,
    help: o.doc.help,
    completion: o.doc.completion,
  )

proc takeRange(p: var ListState, name, item, text: string): Problem =
  ## A value's range option (`--distance 40km..`, `--climb-time farellones₂ ..1h50m`): given again, the last counts.
  p.criteriaGiven = true
  let v = p.values.named(name)
  var spread: Option[Spread]
  let why = takeSpread(v, text, spread)
  if spread.isSome:
    for r in p.c.ranges.mitems:
      if r.value.name == v.name:
        r.item = item
        r.spread = spread.get
        return why
    p.c.ranges.add ValueRange(value: v, item: item, spread: spread.get)
  why

proc takeValue(p: var ListState, name, text: string): Problem {.nimcall.} =
  takeRange(p, name, "", text)

proc takeItemValue(p: var ListState, name, item, text: string): Problem {.nimcall.} =
  takeRange(p, name, item, text)

func takeGps(p: var ListState, wanted: Gps): Problem =
  ## --gps and --no-gps (one or the other: the modes say so).
  p.criteriaGiven = true
  p.c.gps = some(wanted)
  fine

const words* =
  Words(things: "activities", every: "every activity", selection: "selection")
  ## how the activities are named in the steps that involve the selection

type ActivityMode = enum
  ## what the command line may be: each a line of the synopsis (`activityModes`)
  amSelection
  amFound
  amAll
  amAct

func activityModes(): seq[Mode] =
  ## The modes, one for each `ActivityMode`.
  @[
    amSelection: mode("[--sort KEY... [--select]] [-v]", ~"the selection"),
    amFound: mode(
      "CRITERIA [--within | --also] [--sort KEY...] [--select] [-v]",
      ~"the activities the criteria find",
    ),
    amAll: mode(
      "--all [--first N | --last N] [--sort KEY...] [--select] [-v]", ~"every activity"
    ),
    amAct: mode(
      "[CRITERIA [--within] | --all [--first N | --last N]] ACTION", ~"act on them"
    ),
  ]

func activityPieces(offered: seq[Criterion], values: seq[Value]): seq[Piece] =
  ## The pieces of the modes' lines: the filters, those other packages offer among them and the values' ranges (known when
  ## the program runs).
  var contributed = ""
  for o in offered:
    contributed.add " [" & o.doc.names[0] & o.doc.valueText & "]"
  for v in values:
    contributed.add " " & v.synopsis
  @[
    placePiece(true),
    piece(
      "FILTERS",
      "[--duplicates] [--retired] [--names TEXT...] [--paths TEXT...] [--tags TAG...]" &
        contributed &
        " [--starts TIME...] [--gps | --no-gps] [PLACE] [--radius DISTANCE]",
      ~"a filter (`--names`, `--tags`, `--distance` ...)",
    ),
    piece("LIMIT", "--first N | --last N", ~"`--first` or `--last`"),
    piece("CRITERIA", "FILTERS [--invert] [LIMIT] | LIMIT", ~"criteria"),
    piece(
      "ACTION", "--delete | --retire | --unretire | --distinct", ~"what to do to them"
    ),
  ]

proc criteriaSpec*(offered: seq[Criterion] = @[], values: seq[Value]): Spec[ListState] =
  ## The options of `nch activities`, in the order the usage lists them, each with its help, and its modes; the criteria
  ## that other packages offer, then the range option of each value, come after the sports, names and paths.
  result = Spec[ListState](
    modes: activityModes(),
    pieces: activityPieces(offered, values),
    opts:
      @[
        customFlag(
          ListState,
          ["--duplicates"],
          ~"activities that overlap another of yours in time: the same ride imported twice (a file changed or fixed, or a friend's ride imported as yours).  They are listed by their start, so the two are together; retire the one not wanted (`nch activities --duplicates --names ... --retire`).  With `--retired`, the retired that overlap another retired",
          body = (p.criteriaGiven = true; p.c.duplicates = true; fine),
        ),
        customFlag(
          ListState,
          ["--retired"],
          ~"search the retired activities (`--retire`), which are left out of every search, of the selection and of everything shown otherwise",
          body = (p.criteriaGiven = true; p.retired = true; fine),
        ),
        listOption[ListState](
          ["--names"],
          takeNames,
          "TEXT...",
          ~"activities whose name, as it is shown (\"Place / Name\": where it started, and what it is called), contains any of the TEXTs, whatever its case or accents: `--names toyo` finds \"Providencia / El Toyo and back\", `--names toyo farellones` finds either, `--names '/ el toyo'` only a name that starts so; a text with spaces is quoted; \"none\": no name (what is shown is the place alone); \"latest\" or \"previous\": shown the same as that activity",
        ),
        listOption[ListState](
          ["--paths"],
          takePaths,
          "TEXT...",
          ~"the same for the path of the file the activity was imported from (or any other path the same file was seen at): `--paths bowman`, `--paths 2026-10`; the path is shown in a column",
        ),
        listOption[ListState](
          ["--tags"],
          takeTags,
          "TAG...",
          ~"activities that have a tag matching each (all of them: \"and\"), whatever its case or accents; `*` is anything: `--tags bike:cotic`, `--tags 'sport:cycling*'` (quoted, or the shell reads the `*`).  An import gives each activity its sport as a tag: `sport:cycling:road`, or `sport:cycling` when the file says nothing more; the tags that match are shown in a column",
          completion = completesFrom(completeTags),
        ),
        listOption[ListState](
          ["--starts"],
          takeStarts,
          "TIME...",
          ~"activities that started at a TIME, in this computer's time zone: a year (`2025`), a month (`2025-11`), a day (`2025-11-03`), a minute (`2025-11-03T09:30`, or `'2025-11-03 09:30'`) or a second, each the whole of it; a time of day alone (`14:00`) is that minute on any day; `a..b` is from the start of `a` to the end of `b` (`2025-11..2026-02`, `06:00..09:00`; `22:00..02:00` passes midnight), and `a..` and `..b` are open.  The dates are joined with \"or\", and so are the times of day, and the two with \"and\": `--starts 2025 2026-01 06:00..09:00` is the mornings of 2025 and of January 2026.  A warning says when the zones the activities were in would find others",
        ),
        customFlag(
          ListState,
          ["--gps"],
          ~"only activities that have positions (a GPS track)",
          body = takeGps(p, gpsWith),
        ),
        customFlag(
          ListState,
          ["--no-gps"],
          ~"only activities that have none (indoor rides, treadmill runs ...)",
          body = takeGps(p, gpsWithout),
        ),
        customFlag(
          ListState,
          ["--invert"],
          ~"the activities that do NOT meet the criteria (all of them taken together): everything that fails to match, including those that have nothing recorded for a criterion.  \"latest\" and \"previous\" are found before inverting; `--first` and `--last` apply after.  Needs a criterion",
          body = (p.criteriaGiven = true; p.invert = true; fine),
        ),
        custom(
          ListState,
          ["-n", "--first"],
          "N",
          ~"only the first N of the activities that meet the other criteria, in the order of `--sort` (without it, the newest)",
          body = takeCount(p, name, value, false),
        ),
        custom(
          ListState,
          ["--last"],
          "N",
          ~"only the last N of them (without `--sort`, the oldest)",
          body = takeCount(p, name, value, true),
        ),
        sortOption(
          ListState,
          words,
          activityKeys(values),
          "start",
          completesFrom(completeSortKeys),
        ),
      ] & stepOptions(ListState, words) &
      @[
        customFlag(
          ListState,
          ["--delete"],
          ~"delete the activities (with no criteria and no `--all`, those of the selection) and everything made from them: coordinates, route, heart rate, impulses, efforts.  The climbs found in them stay (they are shared), and so do the names on those.  The file of an activity is forgotten as well: importing its folder again would bring the activity back (`--retire` keeps it out).  It asks first, saying what would be deleted (`-y` answers yes; with no terminal and no `-y` nothing is deleted)",
          body = (p.acting = akDelete; fine),
        ),
        customFlag(
          ListState,
          ["--retire"],
          ~"retire the activities (with no criteria and no `--all`, those of the selection): kept, so that importing their folder again does not bring them back, but left out of every search, of the selection, and of everything shown (the totals, the plots, the climbs' ranks, fitness).  For the same ride imported twice (`--duplicates`), or one not to count.  `--retired --unretire` shows them again",
          body = (p.acting = akRetire; fine),
        ),
        customFlag(
          ListState,
          ["--unretire"],
          ~"show the activities again (found with `--retired`), and work out what was left out while they were retired",
          body = (p.acting = akUnretire; fine),
        ),
        customFlag(
          ListState,
          ["--distinct"],
          ~"mark those of the activities that overlap each other in time as not duplicates (a ride and a run at once, two people's rides): `--duplicates` no longer finds them.  Lost when the database is made again",
          body = (p.acting = akDistinct; fine),
        ),
        customFlag(
          ListState,
          ["-v", "--verbose"],
          ~"show more of each activity: where it started (its coordinates, or \"no GPS\" if the file has no positions), the place it started and its name (made when it was imported), its tags, and the path of its file",
          body = (p.verbose = true; fine),
        ),
        helpFlag(ListState),
      ],
  )
  var at = 0 # (the offered ones and the values go before --starts)
  while at < result.opts.len and "--starts" notin result.opts[at].names:
    inc at
  var added: seq[Opt[ListState]]
  for o in offered:
    added.add contributedOption(o)
  for v in values:
    added.add(
      if v.item.isSome:
        itemRangeOption[ListState](v, takeItemValue)
      else:
        rangeOption[ListState](v, takeValue)
    )
  for k, o in added:
    result.opts.insert(o, at + k)
  var inv = 0
  while inv < result.opts.len and "--invert" notin result.opts[inv].names:
    inc inv
  for k, o in nearOptions(ListState, where, "activities"):
    result.opts.insert(o, inv + k)

func placeOf(spot: Option[Spot]): Option[Place] =
  ## What `--from` or `--near` said (none: it was not given).
  if spot.isNone:
    return none(Place)
  let s = spot.get
  case s.kind
  of spLocus:
    case s.locus.kind
    of loPoint:
      some(Place(kind: plPoint, lat: s.locus.at.lat, lon: s.locus.at.lon))
    of loName:
      some(Place(kind: plPlace, name: s.locus.name))
  of spLatest:
    some(Place(kind: plReferent, refers: rfLatest))
  of spPrevious:
    some(Place(kind: plReferent, refers: rfPrevious))

func filtersOf(c: Collected, w: Where[Spot], clock: Clock): seq[Filter] =
  ## The criteria that were given, each once.
  if c.names.values.len > 0 or c.names.refers.isSome or c.names.none:
    result.add Filter(kind: ftNames, listed: c.names)
  if c.starts.len > 0:
    result.add Filter(kind: ftStarts, spans: c.starts, clock: clock)
  if c.paths.len > 0:
    result.add Filter(kind: ftPaths, paths: c.paths)
  if c.tags.len > 0:
    result.add Filter(kind: ftTags, patterns: c.tags)
  for o in c.contributed:
    result.add Filter(kind: ftContributed, contributed: o)
  for r in c.ranges:
    result.add Filter(kind: ftValue, ranged: r)
  if c.gps.isSome:
    result.add Filter(kind: ftGps, gps: c.gps.get)
  if c.duplicates:
    result.add Filter(kind: ftDuplicates)
  let start = placeOf(w.start)
  if start.isSome:
    result.add Filter(kind: ftFrom, place: start.get, radius: w.radius)
  let passes = placeOf(w.passes)
  if passes.isSome:
    result.add Filter(kind: ftNear, place: passes.get, radius: w.radius)

func finish(mode: ActivityMode, st: ListState): Parsed[Request] =
  ## What was read, in the mode found (the modes say what goes together): the action on the scope.
  var w = st.where
  w.settle() # (--radius alone: around where the latest started)
  let filters = filtersOf(st.c, w, clockOf(st.zone))
  var order = none(Sorting)
  if st.sortWords.len > 0:
    let keys = activityKeys(st.values)
    order = sortingOf(keys, st.sortWords)
    if order.isNone:
      return problemWith[Request](sortProblem(keys, st.sortWords))
  let ends = order.get(defaultActivityOrder)
  let limit =
    if st.first.isSome:
      some(Limit(kind: lkFirst, count: st.first.get, order: ends))
    elif st.last.isSome:
      some(Limit(kind: lkLast, count: st.last.get, order: ends))
    else:
      none(Limit)
  let search = searchOf(st.steps, criteria = st.criteriaGiven or w.given())
  if st.retired and search.select:
    return problemWith[Request](
      ~"`--retired` does not go with `--select` (a selection never holds a retired activity)"
    )
  let action =
    case mode
    of amAct:
      Action(kind: st.acting)
    of amSelection, amFound, amAll:
      Action(kind: akList, verbose: st.verbose, select: search.select)
  let scope =
    case search.kind
    of seAll:
      Scope(kind: scAll, allLimit: limit)
    of seFound:
      Scope(
        kind: scMatching,
        filters: filters,
        invert: st.invert,
        limit: limit,
        among: search.among,
        also: search.also,
        retired: st.retired,
      )
    of seSelection:
      Scope(kind: scSelection)
  parsedOk(Request(action: action, scope: scope, order: order))

proc parseArgs*(
    args: seq[string], zone: Timezone, offered: seq[Criterion] = @[], values: seq[Value]
): Parsed[Request] =
  ## The command line of `nch activities`.  Options with values: `--tags A B`, `--names`, `--starts`,
  ## `--paths`, `--climbs` (words up to the next option), `--delete`, `--from` and `--near` (LAT,LON, a place, latest, previous), `--radius DISTANCE` (`3km`, `500m`);
  ## `--first N` (or `-n N`), `--last N`, `--invert`, `--all` (every activity), `--select`
  ## (keep what is listed as the selection), and `-v`/`--verbose` (what to display).  With no
  ## criterion and no `--all` it is the selection that is meant.
  parseModes(
    args,
    criteriaSpec(offered, values),
    ListState(zone: zone, offered: offered, values: values),
    finish,
  )

func namesSql(typed: seq[string], exact: seq[string], noName: bool): Sql =
  ## " and (instr(fold(<shown>), :nameT0) > 0 or <shown> = :nameE0)": the typed text (folded) found anywhere in what is
  ## shown, "Place / Name", whatever its case and accents (see fold.nim), or the whole of it (what `latest` came to).
  ## `noName` (`none` given) is an activity with no name.  Nothing if there is nothing to match.
  if typed.len == 0 and exact.len == 0 and not noName:
    return
  let shown = whereSql("a.start_place", "a.name")
  var parts: seq[string]
  if noName:
    parts.add "(a.name is null or a.name = '')"
  for i, t in typed:
    let n = "nameT" & $i
    parts.add "instr(fold(" & shown & "), :" & n & ") > 0"
    result.args.add (n, arg(foldText(t.strip)))
  for i, e in exact:
    let n = "nameE" & $i
    parts.add shown & " = :" & n
    result.args.add (n, arg(e))
  result.text = " and (" & parts.join(" or ") & ")"

func clockSql(clock: Clock, own: bool): string =
  ## When the activity started, as the clock's text (`starts.nim`): on the computer's clock, or on the one of the zone it
  ## was ridden in where that is known (`own`).
  let computer =
    case clock
    of ckUtc: "datetime(a.start_epoch, 'unixepoch')"
    of ckLocal: "datetime(a.start_epoch, 'unixepoch', 'localtime')"
  if own:
    "coalesce(datetime(a.start_epoch + coalesce(a.zone_offset_s, a.file_offset_s), 'unixepoch'), " &
      computer & ")"
  else:
    computer

func ofTimeOfDay(clock: string): string =
  ## The time of day of a clock's text, in SQL (`clock` is an SQL expression).
  "substr(" & clock & ", " & $(timeOfDayAt + 1) & ")"

func startsSql(spans: seq[ClockSpan], clock: Clock, own: bool): Sql =
  ## " and ((<clock> >= :startL0 and <clock> < :startH0) or ...) and (...)": the activity started in one of the spans of
  ## dates, and in one of those of times of day.
  var kinds: array[SpanKind, seq[string]]
  for i, s in spans:
    let at =
      case s.kind
      of skDate:
        clockSql(clock, own)
      of skTimeOfDay:
        ofTimeOfDay(clockSql(clock, own))
    var ends: seq[string]
    if s.lo.isSome:
      let n = "startL" & $i
      ends.add at & " >= :" & n
      result.args.add (n, arg(s.lo.get))
    if s.hi.isSome:
      let n = "startH" & $i
      ends.add at & " < :" & n
      result.args.add (n, arg(s.hi.get))
    kinds[s.kind].add "(" & ends.join(if s.passesMidnight: " or " else: " and ") & ")"
  for k in SpanKind:
    if kinds[k].len > 0:
      result.text.add " and (" & kinds[k].join(" or ") & ")"

func pathSql(paths: seq[string]): Sql =
  ## " and (instr(fold(f.name), :path0) > 0 or exists (select 1 from seen_file ...))": the text found in any path the
  ## file was imported from (a file can have been seen at several), or in the file's name; whatever its case and
  ## accents (see fold.nim).
  if paths.len == 0:
    return
  var parts: seq[string]
  for i, t in paths:
    let n = "path" & $i
    parts.add "(instr(fold(f.name), :" & n &
      ") > 0 or exists (select 1 from seen_file s where s.file_id = f.id and instr(fold(s.path), :" &
      n & ") > 0))"
    result.args.add (n, arg(foldText(t.strip)))
  result.text = " and (" & parts.join(" or ") & ")"

func matchSql*(
    userId: UserId,
    filters: seq[Resolved],
    columns = sqlOf("a.id"),
    invert = false,
    limit = none(Limit),
    among = amEvery,
    retired = false,
): Sql =
  ## A query for the activities of the user `userId` that meet the filters, giving
  ## `columns` (of `a`, the activity, and `f`, its file).  The one place the
  ## criteria become SQL, used to list them, to count them and to save them.  Every value is bound by name (`sqltext.nim`).
  ## The filters are only `Resolved` ones: nothing in them is still to be found out.  `among` is where it looks: every
  ## activity, or only the selection (`--within`; `--invert` then means those of the selection that do not meet them).
  ## `retired`: the retired activities are searched instead of the others (`--retired`).
  result =
    "select " & columns & " from activity_all a join file f on f.id = a.file_id " &
    "where f.user_id = :user and a.retired = :searchRetired"
  result = result.with("user", int64(userId)).with("searchRetired", retired)
  case among
  of amEvery:
    discard
  of amSelection:
    result = result & " and a.id in " & selectedSql(userId)
  var ordered = filters
  ordered.sort(
    proc(a, b: Resolved): int =
      cmp(ord(a.kind), ord(b.kind))
  )
  var filt = Sql()
    # the criteria, each as " and ...": with --invert, the whole is negated
  for f in ordered:
    case f.kind
    of rtNames:
      filt = filt & namesSql(f.typed, f.exact, f.noName)
    of rtStarts:
      filt = filt & startsSql(f.spans, f.clock, f.own)
    of rtPaths:
      filt = filt & pathSql(f.paths)
    of rtTags:
      filt = filt & tagsSql(f.tags)
    of rtCondition:
      filt = filt & sqlOf(" and (") & f.condition & sqlOf(")")
    of rtValue:
      filt = filt & " and (" & conditionSql(f.asked, f.slot) & ")"
    of rtGps:
      case f.gps
      of gpsWith:
        filt =
          filt &
          " and exists (select 1 from series k where k.activity_id = a.id and k.reading = 'position')"
      of gpsWithout:
        filt =
          filt &
          " and not exists (select 1 from series k where k.activity_id = a.id and k.reading = 'position')"
    of rtDuplicates:
      filt = filt & " and " & overlapSql("a")
    of rtFrom:
      # activities that START within the radius: the spatial index finds those in a box, and the distance on the ground
      # decides (an activity without a start is never near)
      filt =
        filt & " and " &
        boxMeetsSql(
          "a.id", "activity_all", "start_point", "start", f.lat, f.lon, f.km * 1000
        ) &
        " and ST_Distance(a.start_point, MakePoint(:startLon, :startLat, 4326), 1) <= :startM"
    of rtNear:
      # activities whose ROUTE passes within the radius
      filt = filt & " and " & routePassesSql("a.id", "pass", f.lat, f.lon, f.km * 1000)
  # an activity that fails a test because a value is not recorded (null) fails to match, so it matches the inverse
  result =
    result & (
      if invert:
        " and not coalesce((1" & filt & "), 0)"
      else:
        filt
    )
  if limit.isSome:
    result =
      result & " order by " &
      activityOrderSql(limit.get.order, backwards = limit.get.kind == lkLast) &
      sqlOf(" limit :limit").with("limit", limit.get.count)
