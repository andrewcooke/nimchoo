## `nch activities`: the activities, and the selection.  With no criteria it shows the selection, the activities that
## the commands which work on activities (climbs, map ...) use by default; with criteria or `--all` it
## searches all the activities, and `--select` keeps what is listed as the selection.  The selection is kept in the
## database (table `activity_selection`), for the current user, and replaced whenever `--select` is given.
##
## This module is newer than `importer` and reads its tables (activity, file, coords, route) directly.

import std/[options, sequtils, strformat, strutils, tables, times]
import ../../../core/[errors, extension, globals, logfile, markup, tabular]
import ../../library/args/[args, usage]
import ../../library/groups/groups
import ../../library/lookup/lookup
import ../../library/near/near
import ../../library/ui/[pager, style, vocabulary]
import ../../resource/db/[given, statement, store]
import ../../spine/importer/[keep, retired]
import ../../spine/selection/selection
import ../../spine/user/session
import ../../reference/names/places
import ../../registry/subject/[sort, steps, values]
import ../../registry/upkeep/[step, upkeep]
import ../tags/tag
import ./[cmdname, criteria, rows, sorting, table]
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
        Step(
          line: ~"start with all your activities that are not retired (with `--retired`, those that are)."
        ),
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
          line: ~"if `--delete`, `--retire`, `--unretire` or `--distinct`, do that to the result, and stop."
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

const notes =
  ~~"""
  so `--tags 'sport:cycling*' --distance latest~10%` is cycling rides within 10% of the length of your latest cycling ride; select one ride with `--select`, then `--distance previous~10% --active previous~10%` finds rides like it.  `previous` is an error unless exactly one activity is selected.
  """ &
  @[windowNote]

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

type Listing* = object
  ## What `nch activities` lists: what is said before the table, the table (at its natural width), and its last line
  ## ("done: 40 of 1,121 activities"; none when nothing is listed).
  notes*: seq[Line]
  table*: Ruled
  last*: Option[Line]
  saved*: Option[int] ## how many were kept as the selection, if they were

proc listing(
    rows: seq[ListRow],
    columns: seq[Asked],
    zone: Timezone,
    verbose: bool,
    choices: Option[int],
    drawing: Drawing,
    isSelection = false,
    groups: seq[int] = @[],
    shown = Searched(),
): Listing =
  ## The table and its last line, as they are drawn (`isSelection`: the rows are the selection; `groups`: each row's
  ## group, shaded as one; `shown`: the filters by text that have a column).
  let values = columns.mapIt(it.value)
  Listing(
    table: table(rows, values, zone, verbose, room(unbounded, drawing), groups, shown),
    last: some(footerLine(rows, values, choices, isSelection)),
  )

proc showSelection*(
    st: Session, verbose: bool, order: Option[Sorting], zone: Timezone, drawing: Drawing
): Listing {.raises: [StoreError].} =
  ## The stored selection of the store's user, as a listing in the order (none: the selection's own), with a column for
  ## each value it sorts by, as it is drawn.
  var used: seq[Asked]
  var sorted = none(Sorting)
  if order.isSome:
    let r = resolvedOrder(st, order.get)
    used = r.used
    sorted = some(r.order)
  let columns = columnsOf(activityValues(st), used)
  let rows = selectionRows(st, verbose, sorted, columns)
  if rows.len == 0:
    return Listing(
      notes: @[
        ~"nothing is selected: `nch activities --all` lists every activity; with criteria and `--select` some are chosen"
      ]
    )
  listing(
    rows, columns, zone, verbose, some(activityCount(st)), drawing, isSelection = true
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
    ## What the filters need besides themselves, found before they are resolved: the activities they refer to, the
    ## conditions of the criteria other packages offer, and the places named.
    anchors: array[Referent, Option[Anchor]]
    conditions: Table[string, Sql] ## by the option that offered them
    places: Table[string, tuple[lat, lon: float, said: string]]

  Search = object
    ## The filters with `latest` and `previous` worked out, and the notes that say which activities they came to.
    filters: seq[Resolved]
    invert: bool
    limit: Option[Limit]
    among: Among
      ## every activity, or only the selection (`--within`: `latest` is found there too)
    retired: bool ## the retired activities are searched (`--retired`)
    notes: seq[Line]

func nameOf(r: Referent): string =
  case r
  of rfLatest: "latest"
  of rfPrevious: "previous"

proc anchorOf(st: Store, id: ActivityId): Anchor {.raises: [StoreError].} =
  ## What a criterion can use of the activity: what is shown of it, "Place / Name", and where it started (its values are
  ## read from it as they are needed).
  let shown = st.db.scalar(
    string,
    sqlOf("select " & whereSql("start_place", "name") & " from activity where id = :id")
      .with("id", int64(id)),
  )
  Anchor(id: id, shown: shown, start: startOf(st, id))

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
  ## The filter with its values: what it refers to is taken from `env`.  (A criterion that needs a value the activity
  ## does not have is an error that says so.)
  case f.kind
  of ftNames:
    Resolved(
      kind: rtNames,
      typed: f.listed.values,
      noName: f.listed.none,
      exact:
        (if f.listed.refers.isSome: @[env.anchor(f.listed.refers.get).shown]
        else: @[]),
    )
  of ftStarts:
    Resolved(kind: rtStarts, spans: f.spans, clock: f.clock)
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
  of ftGps:
    Resolved(kind: rtGps, gps: f.gps)
  of ftDuplicates:
    Resolved(kind: rtDuplicates)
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

proc zoneNote(st: Session, s: Search): seq[Line] {.raises: [StoreError].} =
  ## A warning if `--starts`, read in the zone each activity was ridden in, would find others (`starts.nim`).
  if not s.filters.anyIt(it.kind == rtStarts):
    return
  var own = s.filters
  for f in own.mitems:
    if f.kind == rtStarts:
      f.own = true
  let differ = st.db.scalar(
    int,
    sqlOf(
      "select count(*) from activity_all a join file f on f.id = a.file_id where f.user_id = :owner"
    )
      .with("owner", int64(st.userId)) & " and (a.id in (" &
      matchSql(
        st.userId,
        s.filters,
        sqlOf("a.id"),
        s.invert,
        among = s.among,
        retired = s.retired,
      ) & ")) != (a.id in (" &
      matchSql(
        st.userId, own, sqlOf("a.id"), s.invert, among = s.among, retired = s.retired
      ) & "))",
  )
  if differ > 0:
    let n = counted(differ, "activity", "activities")
    result.add ~"<warn `--starts` reads times on this computer's clock: on the clocks of the zones they were ridden in, {n} would be chosen differently>"

proc resolveScope(
    st: Session, scope: Scope, zone: Timezone
): Search {.raises: [StoreError].} =
  ## `previous` (in --from, --near, --distance, --active, --names) is the one activity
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
    of ftNames, ftFrom, ftNear, ftStarts, ftPaths, ftTags, ftValue, ftGps, ftDuplicates:
      discard
  if usesPrevious(filters):
    let prev = previousSelected(st)
    result.notes.add ~"previous: {activityText(prev.row, zone)}"
    env.anchors[rfPrevious] = some(anchorOf(st, prev.id))
  # a place's name (the usage's steps): of the places it may mean, the first for which the steps from the filters to
  # those that use `latest` leave an activity (names/places.nim); two names are chosen one at a time, in the order given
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
  result.retired = scope.searchesRetired
  result.limit = scope.limitOf
  result.notes.add zoneNote(st, result)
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
      matchSql(
        st.userId, r.filters, sqlOf("a.id as id"), r.invert, r.limit, r.among, r.retired
      ) & ")"
  result.ids = st.db.query(ActivityId, query & " order by 1")

proc listActivities*(
    st: Session, request: Request, zone: Timezone, drawing: Drawing
): Listing {.raises: [StoreError].} =
  ## List the activities of the scope, the selection if that is what it is (and keep them as the selection if asked), as
  ## it is drawn.
  doAssert request.action.kind == akList
  let verbose = request.action.verbose
  if not request.scope.searches:
    # no criteria: the selection, in its own order or the one given (kept with it if asked)
    if request.action.select and request.order.isSome:
      let order = resolvedOrder(st, request.order.get).order
      st.replaceSelection(
        st.db.query(
          ActivityId,
          sqlOf(
            "select a.id from activity a join file f on f.id = a.file_id where a.id in "
          ) & selectedSql(st.userId) & " order by " & activityOrderSql(order),
        )
      )
    return showSelection(st, verbose, request.order, zone, drawing)
  let r = resolveScope(st, request.scope, zone)
  let sorted =
    resolvedOrder(st, request.order.get(defaultActivityOrder), askedOf(r.filters))
  let order = sorted.order
  var saved = none(int)
  # the usage's steps: every activity, or the selection (--within); the filters; the limit
  let found =
    matchSql(st.userId, r.filters, sqlOf("a.id"), r.invert, r.limit, r.among, r.retired)
  # --also adds the selection
  var listed = sqlOf("a.id in (") & found & ")"
  if request.scope.kind == scMatching and request.scope.also:
    listed = listed & " or a.id in " & selectedSql(st.userId)
  # --select replaces it (before the list is drawn, so that the select style shows the selection after the command);
  # what is listed is then the selection, read as such, so that the search (which may be slow: `--near`) is made once
  if request.action.select:
    let ids = st.db.query(
      ActivityId,
      sqlOf("select a.id from activity a join file f on f.id = a.file_id where ") &
        listed & " order by " & activityOrderSql(order),
    )
    if ids.len == 0:
      raiseStore(nothingToSelect(words).plainText)
    st.replaceSelection(ids)
    saved = some(ids.len)
    listed = "a.id in " & selectedSql(st.userId)
  # the list; the select style marks those listed that are in the selection after the command
  let columns = columnsOf(activityValues(st), askedOf(r.filters) & sorted.used)
  # (a filter by text has a column, as a value used has: the tags --tags matched, the path --paths found)
  var matching: seq[TagPattern]
  for f in r.filters:
    if f.kind == rtTags:
      matching.add f.tags
  let shown =
    Searched(tags: matching.len > 0, paths: r.filters.anyIt(it.kind == rtPaths))
  let rows = readRows(
    st,
    orderedRows(verbose, st.userId, listed, activityOrderSql(order), shown, matching),
    columns,
  )
  let total = activityCount(st)
  var groups: seq[int] # (each row's group of rides that overlap; none: each row its own)
  if request.order.isNone and r.filters.anyIt(it.kind == rtDuplicates):
    # (listed by their start, the rides that overlap are side by side: each group shaded as one)
    let ids = rows.mapIt(it.id)
    groups = groupNumbers(ids, groupsOf(ids, overlapPairs(st, ids)))
  result = listing(
    rows,
    columns,
    zone,
    verbose,
    some(total),
    drawing,
    isSelection = request.action.select,
    groups = groups,
    shown = shown,
  )
  result.notes = r.notes
  result.saved = saved

func retiredText(n: int): Line =
  ## Said when every activity is listed and some are retired.
  let what =
    if n == 1:
      "1 activity is retired"
    else:
      count(n) & " activities are retired"
  ~"{what} (hidden; `nch activities --retired` shows them)"

proc keepRetired(
    g: Globals, st: Session, ids: seq[ActivityId], retired: bool
) {.raises: [StoreError].} =
  ## The lines of the script of settings (`db/given`) for the activities retired, or shown again: one for them all, but
  ## for each that starts with another, which its file's path tells apart.
  let twins = twinsOf(st, ids)
  for t in twins:
    let key = st.ofUser(
      @[commandName, "--retire", "--starts"] & startsOf(st, @[t.id]) &
        @["--paths", t.path]
    )
    if retired:
      g.keep(st.path, key)
    else:
      g.forget(st.path, key)
  let alone = startsOf(st, ids.filterIt(it notin twins.mapIt(it.id)))
  let key = st.ofUser(@[commandName, "--retire", "--starts"])
  if retired:
    g.keepAmong(st.path, key, add = alone, drop = @[])
  else:
    g.keepAmong(st.path, key, add = @[], drop = alone)

proc tellUnfound(g: Globals, st: Session, scope: Scope) {.raises: [StoreError].} =
  ## Say what a line of the script of settings is about that is not there (`globals.notThere`).
  if g.repeating.isNil:
    return
  let filters = scope.filtersOf
  for f in filters:
    if f.kind == ftStarts:
      g.tellMissing(st, f.spans, f.clock)

proc actOn(
    g: Globals, st: Session, act: ActionKind, scope: Scope, zone: Timezone
): int {.raises: [StoreError].} =
  ## `--retire`, `--unretire`: on the activities the scope finds (the selection, with no criteria).  What was left out
  ## while they were retired is worked out again when they are shown again.
  let m = matchingIds(st, scope, zone)
  for l in m.notes:
    g.show(osOut, l)
  let retiring = act == akRetire
  let changed = setRetired(st, m.ids, retiring)
  g.keepRetired(st, m.ids, retiring)
  g.tellUnfound(st, scope)
  let n = counted(changed.len, "activity", "activities")
  let said =
    if changed.len == 0:
      ~"nothing to do: {counted(m.ids.len, \"activity\", \"activities\")} found, none to change"
    elif retiring:
      ~"retired {n}: hidden from the searches (`nch activities --retired` finds them; `--unretire` shows them again)"
    else:
      ~"{n} shown again"
  if changed.len > 0:
    g.log.log(lvInfo, commandName, leSaved, said.plainText)
  if changed.len > 0 and not retiring:
    let kept = bringUpToDate(g, st, commandName, shAll, allTasks(g))
    g.sayAdvisories(commandName, kept.advisories)
    if not kept.ok:
      return exitFailure
  g.done(said)
  exitOk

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
  # what the values and criteria read (the climbs, for `climb-time`), brought up to date first
  let tasks = tasksReading(g, request.tablesRead(values))
  let kept = bringUpToDate(g, st, commandName, shAll, tasks)
  g.sayAdvisories(commandName, kept.advisories)
  if not kept.ok:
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
    of akRetire, akUnretire:
      return actOn(g, st, request.action.kind, request.scope, zone)
    of akDistinct:
      let m = matchingIds(st, request.scope, zone)
      for l in m.notes:
        g.show(osOut, l)
      for (a, b) in overlapPairs(st, m.ids):
        g.keep(
          st.path,
          st.ofUser(@[commandName, "--distinct", "--starts"] & startsOf(st, @[a, b])),
        )
      let n = markDistinct(st, m.ids)
      g.tellUnfound(st, request.scope)
      let said =
        if n == 0:
          ~"nothing to do: no two of {counted(m.ids.len, \"activity\", \"activities\")} overlap"
        else:
          ~"{counted(n, \"pair\", \"pairs\")} of activities marked as not duplicates (`--duplicates` leaves them out)"
      if n > 0:
        g.log.log(lvInfo, commandName, leSaved, said.plainText)
      g.done(said)
      return exitOk
    of akList:
      let r = listActivities(st, request, zone, g.room(osOut).drawing)
      if request.scope.kind == scAll:
        let hidden = countRetired(st)
        if hidden > 0:
          g.warn retiredText(hidden)
      if r.saved.isSome:
        g.log.log(
          lvInfo, commandName, leSaved, counted(r.saved.get, "activity", "activities")
        )
      showTabled(g, Tabled(before: r.notes, table: r.table, last: r.last))
      exitOk
  except StoreError as e:
    failure(g, "nch activities", e.msg)
