## `nch activities`: the activities, and the selection.  With no criteria it shows the selection, the activities that
## the commands which work on activities (climbs, map ...) use by default; with criteria or `--all` it
## searches all the activities, and `--select` keeps what is listed as the selection.  The selection is kept in the
## database (table `activity_selection`), for the current user, and replaced whenever `--select` is given.
##
## This module is newer than `importer` and reads its tables (activity, file, coords, route) directly.

import std/[options, sequtils, strformat, strutils, tables, times]
import ../../../core/[errors, extension, globals, logfile]
import ../../library/args/[args, usage]
import ../../library/fold/fold
import ../../library/lookup/lookup
import ../../library/near/near
import ../../library/ui/[style, vocabulary]
import ../../resource/db/[statement, store]
import ../../spine/selection/selection
import ../../spine/upkeep/upkeep
import ../../spine/user/session
import ../../reference/names/places
import ../../registry/subject/[sort, steps, values]
import ./[cmdname, criteria, rename, rows, sorting, table]
import ./deleterun as deleteRun
export cmdname

{.push raises: [].}

func intro(): seq[Line] =
  ## The introduction: the steps of a search (`subject/steps`, with the place-name steps of `near`).
  let filters = @[
    Step(
      key: "filters",
      line:
        ~"apply the filters (criteria) that do not use latest, combined with \"and\".",
    ),
    Step(line: ~"the special value latest is the most recent activity remaining."),
    Step(
      key: "latest", line: ~"apply the filters that use latest, combined with \"and\"."
    ),
  ]
  @[
    ~"show the activities of the selection: the ones that other commands (`climbs`, `map` ...) use unless they are told otherwise.  with criteria (or `--all`), the activities listed are found in these steps:"
  ] &
    stepLines(
      @[
        Step(line: ~"start with all your activities."),
        Step(
          line: ~"the special value previous is the current selection, if it is one activity."
        ),
        withinStep(words),
        Step(line: placesStep()),
        Step(line: eachPlaceStep("activities", leave(filters)), inner: filters),
        Step(
          line: ~"if `--invert`, use instead the activities of step #within# that steps #filters# and #latest# left out."
        ),
        Step(line: ~"apply `--first` and `--last`, in the order of `--sort`."),
        alsoStep(words),
        Step(
          line: ~"if `--delete` or `--rename`, delete or rename the result, and stop."
        ),
        selectStep(words),
        displayStep(words),
      ],
      @[
        ~"`latest` and `previous` can be referred to in criteria (`--distance latest~10%`, `--from latest`, `--names previous` ...).",
        skippedLine(words) &
          ~"  `--all` is the criterion that keeps everything: `nch activities --all` lists every activity, and `--all --delete` deletes them all.",
      ],
    )

const notes = ~~"""
  so `--tags 'sport:cycling*' --distance latest~10%` is cycling rides within 10% of the length of your latest cycling ride; select one ride with `--select`, then `--distance previous~10% --active previous~10%` finds rides like it.  `previous` is an error unless exactly one activity is selected.
  """

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch activities`, described (for tab completion).
  criteriaSpec(
    g.extensions.get(activityCriterionPoint),
    activityValues(g.extensions.get(valuePoint)),
  ).argsDoc

proc usageText*(
    room: Room, offered: seq[Criterion] = @[], values: seq[Value]
): seq[Line] =
  ## The usage: the synopsis (made from the modes), the introduction, the options (made from their descriptions) and the
  ## notes, all wrapped to `room`.
  let spec = criteriaSpec(offered, values)
  usageOf(commandName, headOptions, spec.argsDoc, room, intro(), notes)

proc startOf(
    st: Store, activityId: ActivityId
): Option[(float, float)] {.raises: [StoreError].} =
  ## Where an activity started (latitude, longitude); none if it has no positions.
  let c = st.db.scalar(
    tuple[lat, lon: Option[float]],
    "select ST_Y(start_point), ST_X(start_point) from activity where id = :id",
    id = activityId,
  )
  if c.lat.isSome and c.lon.isSome:
    result = some((c.lat.get, c.lon.get))

proc listing(
    rows: seq[ListRow],
    columns: seq[Asked],
    zone: Timezone,
    room: Room,
    verbose: bool,
    choices: Option[int],
    isSelection = false,
): seq[Line] =
  ## The table and its last line (where there is no colour, `room.marked`, the selection in brackets; `isSelection`: the
  ## rows are the selection).
  let values = columns.mapIt(it.value)
  result = table(rows, values, zone, verbose, room)
  result.add footerLine(rows, values, choices, isSelection, room.marked)

proc showSelection*(
    st: Session, verbose: bool, order: Sorting, zone: Timezone, room: Room
): seq[Line] {.raises: [StoreError].} =
  ## The stored selection of the store's user, as a listing in the order.
  let sorted = resolvedOrder(st, order)
  let columns = columnsOf(activityValues(st), sorted.used)
  let rows = selectionRows(st, verbose, sorted.order, columns)
  if rows.len == 0:
    return @[
      ~"nothing is selected: `nch activities --all` lists every activity; with criteria and `--select` some are chosen"
    ]
  result = listing(
    rows, columns, zone, room, verbose, some(activityCount(st)), isSelection = true
  )

proc latestAmong(
    st: Store, match: Sql
): Option[tuple[id: ActivityId, row: ListRow]] {.raises: [StoreError].} =
  ## The newest activity of those a query finds (one giving `id` and the row columns).
  let ordered = " from (" & match & ") order by start_epoch desc, id desc limit 1"
  let rows = readRows(st, "select " & rowFields & ordered, @[])
  if rows.len == 0:
    return none(tuple[id: ActivityId, row: ListRow])
  some((id: st.db.scalar(ActivityId, "select id" & ordered), row: rows[0]))

proc previousSelected(
    st: Session
): tuple[id: ActivityId, row: ListRow] {.raises: [StoreError].} =
  ## The one activity of the stored selection (what `previous` means).  An error unless
  ## there is exactly one.
  let n = selectedCount(st)
  if n != 1:
    raiseStore(
      fmt"`previous` needs a selection of exactly one activity, and it has {n} (see `nch activities`)"
    )
  let rows = readRows(
    st,
    "select " & rowColumns(false, st.userId) &
      " from activity a join file f on f.id = a.file_id where a.id in " &
      selectedSql(st.userId),
    @[],
  )
  (
    id: st.db.scalar(ActivityId, sqlOf("select * from ") & selectedSql(st.userId)),
    row: rows[0],
  )

type
  Env = object
    ## What the filters need besides themselves, found before they are resolved: the activities they refer to, what a number
    ## in `--names` meant, the conditions of the criteria other packages offer, and the places named.
    anchors: array[Referent, Option[Anchor]]
    nameTexts: Option[seq[string]]
      ## `--names` without the numbers that meant an activity
    nameIds: seq[int64]
    conditions: Table[string, Sql] ## by the option that offered them
    places: Table[string, tuple[lat, lon: float, said: string]]

  Search = object
    ## The filters with `latest` and `previous` worked out, and the notes that say which activities they came to.
    filters: seq[Resolved]
    invert: bool
    limit: Option[Limit]
    among: Among
      ## every activity, or only the selection (`--within`: `latest` is found there too)
    notes: seq[Line]

func nameOf(r: Referent): string =
  case r
  of rfLatest: "latest"
  of rfPrevious: "previous"

proc anchorOf(st: Store, id: ActivityId): Anchor {.raises: [StoreError].} =
  ## What a criterion can use of the activity: its name and start place whole and where it started (its values are read
  ## from it as they are needed).
  let r = st.db.scalar(
    tuple[name, start: Option[string]],
    "select nullif(name, ''), nullif(start_place, '') from activity where id = :id",
    id = id,
  )
  Anchor(id: id, name: r.name, startPlace: r.start, start: startOf(st, id))

proc anchor(env: Env, r: Referent): Anchor =
  ## The activity `r` stands for (found before the filters are resolved: a missing one is a bug).
  doAssert env.anchors[r].isSome,
    "the activity a criterion refers to was not looked for"
  env.anchors[r].get

func slotOf(v: Value): string =
  ## What names the ends of a value's range in the query (a value's name may hold a hyphen, which SQL's names cannot).
  "range" & v.name.filterIt(it.isAlphaNumeric).join

proc resolveFilter(
    st: Session, f: Filter, env: Env
): Resolved {.raises: [StoreError].} =
  ## The filter with its values: what it refers to is taken from `env`.  (A criterion that needs a value the activity does not
  ## have is an error that says so.)
  case f.kind
  of ftNames:
    Resolved(
      kind: rtNames,
      typed: env.nameTexts.get(f.listed.values),
      noValue: f.listed.none,
      exact:
        (if f.listed.refers.isSome: @[env.anchor(f.listed.refers.get).name]
        else: @[]),
      ids: env.nameIds,
    )
  of ftStarts:
    Resolved(
      kind: rtStarts,
      typed: f.listed.values,
      noValue: f.listed.none,
      exact: (
        if f.listed.refers.isSome:
          @[env.anchor(f.listed.refers.get).startPlace]
        else:
          @[]
      ),
    )
  of ftPaths:
    Resolved(kind: rtPaths, paths: f.paths)
  of ftTags:
    Resolved(kind: rtTags, tags: f.patterns)
  of ftContributed:
    Resolved(kind: rtCondition, condition: env.conditions.must(f.contributed.option))
  of ftValue:
    let (v, spread) = (f.ranged.value, f.ranged.spread)
    var asked = Asked(value: v)
    if v.item.isSome:
      asked.item = some(v.item.get.find(st, f.ranged.item))
    asked.range = some(
      if not spread.byReference:
        spread.range
      else:
        let x = figureOf(st, asked, env.anchor(spread.refers).id)
        if x.isNone:
          let what =
            if v.item.isSome:
              fmt"{v.name} on {f.ranged.item}"
            else:
              v.name
          raiseStore(fmt"the {nameOf(spread.refers)} activity has no {what}")
        around(x.get, spread.tol)
    )
    Resolved(kind: rtValue, asked: asked, slot: slotOf(v))
  of ftAfter:
    Resolved(kind: rtAfter, at: f.at)
  of ftBefore:
    Resolved(kind: rtBefore, at: f.at)
  of ftDates:
    Resolved(kind: rtDates, days: f.days)
  of ftGps:
    Resolved(kind: rtGps, gps: f.gps)
  of ftFrom, ftNear:
    var at: (float, float)
    case f.place.kind
    of plPoint:
      at = (f.place.lat, f.place.lon)
    of plPlace:
      let p = env.places.must(f.place.name)
      at = (p.lat, p.lon)
    of plReferent:
      let start = env.anchor(f.place.refers).start
      if start.isNone:
        raiseStore(
          fmt"the {nameOf(f.place.refers)} activity has no start position (to measure from)"
        )
      at = start.get
    if f.kind == ftFrom:
      Resolved(kind: rtFrom, lat: at[0], lon: at[1], km: startKm(f.radius))
    else:
      Resolved(kind: rtNear, lat: at[0], lon: at[1], km: passKm(f.radius))

proc numbersAsIds(
    st: Session, texts: seq[string], notes: var seq[Line]
): tuple[texts: seq[string], ids: seq[int64]] {.raises: [StoreError].} =
  ## A whole number in `--names` that no activity's name holds is the number of an activity (`--names 737`): a name that
  ## has the digits wins, so a number can always be searched for as text by being in a name.  A note says which it was.
  for t in texts:
    var n: int
    let whole =
      t.len > 0 and t.allIt(it in {'0' .. '9'}) and parseIntIn(t, 1, high(int), n)
    if whole and
        st.db.scalar(
          int,
          "select count(*) from activity a join file f on f.id = a.file_id where f.user_id = :owner and instr(fold(a.name), :typed) > 0",
          owner = st.userId,
          typed = foldText(t),
        ) == 0 and
        st.db.scalar(
          int,
          "select count(*) from activity a join file f on f.id = a.file_id where f.user_id = :owner and a.id = :id",
          owner = st.userId,
          id = n,
        ) > 0:
      result.ids.add int64(n)
      notes.add ~"no activity name has '{t}': using activity {n}"
    else:
      result.texts.add t

proc latestOf(
    st: Session, filters: seq[Filter], env: Env, among: Among
): Option[tuple[id: ActivityId, row: ListRow]] {.raises: [StoreError].} =
  ## `latest`: the newest activity that meets every filter without what refers to it (the usage's steps).
  var base: seq[Resolved]
  for f in filters:
    let rest = f.withoutLatest
    if rest.isSome:
      base.add resolveFilter(st, rest.get, env)
  latestAmong(
    st,
    matchSql(
      st.userId,
      base,
      sqlOf("a.id as id, ") & rowColumns(false, st.userId),
      among = among,
    ),
  )

func placeToChoose(f: Filter, env: Env): bool =
  ## Whether the filter names a place not chosen yet.
  f.kind in {ftFrom, ftNear} and f.place.kind == plPlace and
    f.place.name notin env.places

proc findsAny(
    st: Session, filters: seq[Filter], env: Env, among: Among
): bool {.raises: [StoreError].} =
  ## Whether the filters (the usage's steps from the filters to those that use `latest`, without `--invert`), with the
  ## places chosen so far and without those still to be chosen, leave any activity: how a place is tried.
  let active = filters.filterIt(not it.placeToChoose(env))
  var e = env
  if usesLatest(active):
    let found = latestOf(st, active, e, among)
    if found.isNone:
      return false
    e.anchors[rfLatest] = some(anchorOf(st, found.get.id))
  var rs: seq[Resolved]
  for f in active:
    rs.add resolveFilter(st, f, e)
  st.db.scalar(
    int, sqlOf("select exists (") & matchSql(st.userId, rs, among = among) & ")"
  ) == 1

func askedOf(filters: seq[Resolved]): seq[Asked] =
  ## The values the filters ask about, with their ranges.
  for f in filters:
    if f.kind == rtValue:
      result.add f.asked

proc resolveScope(
    st: Session, scope: Scope, zone: Timezone
): Search {.raises: [StoreError].} =
  ## `previous` (in --from, --near, --distance, --active, --names, --starts) is the one activity
  ## that was selected before; `latest` is the newest activity among those that meet the
  ## criteria that do not mention `latest` (as the usage's steps say).  `previous` is found first, so a criterion that
  ## uses it is one of those among which `latest` is found.
  let filters = scope.filtersOf
  result.among = scope.amongOf
  var env: Env
  for f in filters:
    case f.kind
    of ftContributed:
      let r = f.contributed.resolve(st, f.contributed.values)
      env.conditions[f.contributed.option] = r.condition
    of ftNames:
      let found = numbersAsIds(st, f.listed.values, result.notes)
      env.nameTexts = some(found.texts)
      env.nameIds = found.ids
    of ftFrom, ftNear, ftStarts, ftPaths, ftTags, ftValue, ftAfter, ftBefore, ftDates,
        ftGps:
      discard
  if usesPrevious(filters):
    let prev = previousSelected(st)
    result.notes.add ~"previous: {activityText(prev.row, zone)}"
    env.anchors[rfPrevious] = some(anchorOf(st, prev.id))
  # a place's name (the usage's steps): of the places it may mean, the first for which the steps from the filters to those
  # that use `latest` leave an activity (names/places.nim); two names are chosen one at a time, in the order given
  for f in filters:
    if f.placeToChoose(env):
      let name = f.place.name
      let tried = env
      let among = result.among
      let finds = proc(lat, lon: float): bool {.closure, raises: [StoreError].} =
        var e = tried
        e.places[name] = (lat: lat, lon: lon, said: "")
        findsAny(st, filters, e, among)
      let p = placeNamed(st, name, finds)
      env.places[name] = (lat: p.lat, lon: p.lon, said: p.said)
  if usesLatest(filters):
    let found = latestOf(st, filters, env, result.among)
    if found.isNone:
      raiseStore(
        "`latest` is the newest activity that meets the other criteria, and none does"
      )
    result.notes.add ~"latest: {activityText(found.get.row, zone)}"
    env.anchors[rfLatest] = some(anchorOf(st, found.get.id))
  for f in filters:
    result.filters.add resolveFilter(st, f, env)
  for (f, r) in zip(filters, result.filters):
    if f.kind in {ftFrom, ftNear}:
      let said =
        case f.place.kind
        of plPoint:
          ""
        of plPlace:
          env.places.must(f.place.name).said
        of plReferent:
          fmt"the start of the {nameOf(f.place.refers)} activity"
      result.notes.add plain(nearNote(f.kind == ftNear, r.lat, r.lon, said, r.km))
  result.invert = scope.inverts
  result.limit = scope.limitOf
  if result.limit.isSome:
    var limit = result.limit.get
    limit.order = resolvedOrder(st, limit.order, askedOf(result.filters)).order
    result.limit = some(limit)

proc matchingIds(
    st: Session, scope: Scope, zone: Timezone
): tuple[ids: seq[ActivityId], notes: seq[Line]] {.raises: [StoreError].} =
  ## The ids of the current user's activities the scope means: the selection if there are no criteria and no `--all`,
  ## else the activities found among all of them.  (And the notes that say which activity `latest` or `previous` was.)
  var query: Sql
  if not scope.searches:
    query = sqlOf("select * from ") & selectedSql(st.userId)
  else:
    let r = resolveScope(st, scope, zone)
    result.notes = r.notes
    query =
      "select id from (" &
      matchSql(st.userId, r.filters, sqlOf("a.id as id"), r.invert, r.limit, r.among) &
      ")"
  result.ids = st.db.query(ActivityId, query & " order by 1")

proc listActivities*(
    st: Session, request: Request, zone: Timezone, room: Room
): tuple[lines: seq[Line], saved: Option[int]] {.raises: [StoreError].} =
  ## List the activities of the scope, the selection if that is what it is (and keep them as the selection if asked); `saved`
  ## is how many were kept, if they were.
  doAssert request.action.kind == akList
  let verbose = request.action.verbose
  if not request.scope.searches:
    # no criteria: the selection, kept in the order given if asked
    let order =
      if request.order.isSome:
        resolvedOrder(st, request.order.get).order
      else:
        keptActivityOrder(st)
    if request.action.select:
      st.reorderSelection(order.words)
    result.lines = showSelection(st, verbose, order, zone, room)
    return
  let r = resolveScope(st, request.scope, zone)
  let sorted =
    resolvedOrder(st, request.order.get(defaultActivityOrder), askedOf(r.filters))
  let order = sorted.order
  result.lines = r.notes
  # the usage's steps: every activity, or the selection (--within); the filters; the limit
  let found = matchSql(st.userId, r.filters, sqlOf("a.id"), r.invert, r.limit, r.among)
  # --also adds the selection
  var listed = sqlOf("a.id in (") & found & ")"
  if request.scope.kind == scMatching and request.scope.also:
    listed = listed & " or a.id in " & selectedSql(st.userId)
  # --select replaces it (before the list is drawn, so that the select style shows the selection after the command); what
  # is listed is then the selection, read as such, so that the search (which may be slow: `--near`) is made once
  if request.action.select:
    let ids = st.db.query(
      ActivityId,
      sqlOf("select a.id from activity a join file f on f.id = a.file_id where ") &
        listed,
    )
    st.replaceSelection(ids, order.words)
    result.saved = some(ids.len)
    listed = "a.id in " & selectedSql(st.userId)
  # the list; the select style marks those listed that are in the selection after the command
  let columns = columnsOf(activityValues(st), askedOf(r.filters) & sorted.used)
  let rows = readRows(st, orderedRows(verbose, st.userId, listed, order), columns)
  let total = activityCount(st)
  result.lines.add listing(
    rows, columns, zone, room, verbose, some(total), isSelection = request.action.select
  )

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch activities ARGS`; returns the exit status.
  let zone = local()
  let offered = g.extensions.get(activityCriterionPoint)
  let values = activityValues(g.extensions.get(valuePoint))
  let parsed = parseArgs(args, zone, offered, values)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut), offered, values)
    return exitOk
  of pkProblem:
    return usageError(
      g, "nch activities", usageText(g.room(osErr), offered, values), parsed.problem
    )
  of pkUnit:
    return unitRetry(g, "nch activities", parsed.fix, run)
  of pkOk:
    discard
  let request = parsed.params
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch activities", e.msg)
  defer:
    st.close()
  # what the values asked about read (the climbs, for `climb-time`), brought up to date first
  let tasks = tasksOf(values, request.valuesUsed)
  if tasks.len > 0 and not bringUpToDate(g, st, commandName, quiet = false, tasks):
    return exitFailure
  try:
    case request.action.kind
    of akDelete:
      let m = matchingIds(st, request.scope, zone)
      for l in m.notes:
        g.show(osOut, l)
      let searched = request.scope.searches
      return runDelete(
        g,
        st,
        m.ids,
        parsed.yOrN,
        if searched:
          ~"no activity meets the criteria: nothing to delete"
        else:
          ~"nothing is selected: `nch activities CRITERIA --select` chooses activities, or give criteria or `--all`",
        zone,
      )
    of akRename:
      let m = matchingIds(st, request.scope, zone)
      for l in m.notes:
        g.show(osOut, l)
      if m.ids.len == 0:
        g.warn(
          if request.scope.searches:
            ~"no activity meets the criteria: nothing to rename"
          else:
            ~"nothing is selected: `nch activities CRITERIA --select` chooses activities, or give criteria or `--all`"
        )
        return exitOk
      return renameActivities(g, st, m.ids)
    of akList:
      let r = listActivities(st, request, zone, g.room(osOut))
      if r.saved.isSome:
        g.log.log(
          lvInfo, commandName, leSaved, counted(r.saved.get, "activity", "activities")
        )
      g.showAll(osOut, r.lines)
      exitOk
  except StoreError as e:
    failure(g, "nch activities", e.msg)
