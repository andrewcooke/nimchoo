## `nch import`: put the activities of FIT files into the database.  When it is done what is kept is brought up to date
## (`upkeep/tasks`), then the packages that asked (the point `afterImportPoint`) do their part with the new activities:
## `selection` makes them the selection, `climbs` their climbs the climbs selection.  (The module is not called `import`
## because that is a Nim keyword.)

import std/[cpuinfo, options]
import ../../../core/[errors, extension, globals, logfile, markup]
import ../../library/args/[args, usage]
import ../../library/ui/[live, style, units]
import ../../resource/db/[importing, statement, store]
import ../user/session
import ../../registry/upkeep/[step, upkeep]
import
  ./[
    after, batch, cmdname, display, events, logsink, params, readers, retired, sinks,
    steps,
  ]
export cmdname

const intro = @[
  ~"Put the activities in files (FIT) into the database.  Each PATH is a file, or a directory that is searched (recursively, following symbolic links) for the files it reads ({patterns()}).  A file whose path, size and modification time are as when it was last looked at is skipped without being read (this includes files whose content could not be imported: `--slow` tries them again); a file that cannot be imported is reported and the others carry on.  What happened is written to the log (see `nch log --help`).  The new activities are then named, from the places they went through (the names are downloaded the first time they are needed).  The activities added become your selection, ready for `nch climbs` or `nch map`, and their climbs your climbs selection (if nothing was added both are left as they were).  The exit status is 1 if a file could not be imported or a step after the import failed (the activities imported stay).  New activities that overlap others of yours in time (the same ride imported twice?) are imported, and a warning at the end says so (`nch activities --duplicates` lists them).",
  ~"What you gave by hand (the FTHR and zones, landmarks, models, tags, new names, what is retired or marked as distinct) is given again before and after every import, from the commands kept in a file beside the database (its name with `.sh` after it): so it is there in a database made again.  At the end a line says how many wait for a ride or a climb that is not imported.",
  ~"A PATH can be a template that gives tags: in a part of it (between two /), `{{name}}` catches text that becomes the tag `name:TEXT`, `{{}}` text that is the tag itself, and `*` matches any text and gives no tag.  `nch import ~/fit/bike/{{bike}}` imports every file under ~/fit/bike/cotic with the tag `bike:cotic`, and so on for each directory there; `nch import '~/fit/{{bike}}/*/{{}}.fit'` gives `bike:...` from the directory and the file's name as a tag (quoted, so that the shell leaves the `*` alone).  What cannot be a tag (a space, a dot) is a warning, and the file is imported without it.  Every activity also has its sport as a tag (`sport:cycling:road`), and what recorded it, as the file names them: the head unit (`unit:edge_130_plus`) and each kind of sensor (`sensor:heart_rate`).  Tags are given only to files imported for the first time: a file already in the database keeps the tags it has.",
]

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch import`, described (for tab completion).
  importSpec().argsDoc

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, importSpec().argsDoc, room, intro)

{.push raises: [].}

proc defaultJobs(): int =
  ## The number of threads to read and decode files with: the number of processors, but not more than `maxDefaultJobs`.
  min(max(1, countProcessors()), maxDefaultJobs)

proc newestActivity(st: Store): Option[ActivityId] {.raises: [StoreError].} =
  ## The highest activity id there is (none if there is no activity): what is imported after it is new.
  st.db.scalar(Option[ActivityId], "select max(id) from activity")

proc newActivities(
    st: Session, after: Option[ActivityId]
): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities of this user added after the activity `after` (all of them, if none): what this import made.
  st.db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where (:after is null or a.id > :after) and f.user_id = :userId order by a.id""",
    after = after,
    userId = st.userId,
  )

func overlapText*(n: int): Line =
  ## Said when new activities overlap others of the user's in time.
  let what =
    if n == 1:
      "1 new activity overlaps another of yours"
    else:
      count(n) & " new activities overlap others of yours"
  ~"{what} in time (the same ride twice?): `nch activities --duplicates` lists them"

proc runImport(
    g: Globals, targets: seq[string], opts: ImportOptions
): int {.raises: [].} =
  ## Put the activities of the FIT files into the database, then name the ones that have no name, then do what the
  ## packages asked; returns the exit status.
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return failure(g, "nch import", e.msg)
  let (alone, importing) = startImport(st.path)
  if not alone: # (another started since the command did: `head`)
    return failure(g, "nch import", importRunningText)
  defer:
    importing.finish()
  let logged = g.log.enabled
  let screen =
    if not opts.quiet and canLive():
      liveSink(
        newTerminalLive(paintOf(g, osErr)),
        logged,
        proc(l: Line) {.closure, raises: [].} =
          g.show(osOut, l),
        proc(l: Line) {.closure, raises: [].} =
          g.show(osErr, l),
      )
    else:
      plainSink(g, opts.quiet, logged)
  let sink =
    if g.log.enabled:
      fanOut(@[screen, logSink(g.log)])
    else:
      screen
  var before = none(ActivityId)
  try:
    before = newestActivity(st)
  except StoreError as e:
    return failure(g, "nch import", e.msg)
  let summary = importPaths(st, targets, opts, sink)
  # what is kept up to date (the terrain), then what the packages that asked do after an import, whether or not it
  # brought new activities (the names, the climbs, the selection); one that fails does not undo the import, but the run
  # has failed
  let shown = if opts.quiet: shFailures else: shAll
  var kept = bringUpToDate(g, st, commandName, shown, allTasks(g))
  var afterFailed = not kept.ok
  var overlaps = 0
  try:
    let ids = newActivities(st, before)
    overlaps = overlapping(st, ids)
    for step in g.extensions.get(afterImportPoint):
      let run = step.run
      let work = proc(
          st: Session, ctx: StepContext
      ): seq[StepReport] {.closure, raises: [StoreError, DownloadError].} =
        run(st, ids, ctx)
      let failed = step.failed & " (the activities are imported)"
      let done = runStep(g, st, commandName, shown, failed, work)
      kept = kept & done
      if not done.ok:
        afterFailed = true
  except StoreError as e:
    afterFailed = true
    discard failure(g, "nch import", ~"the new activities could not be listed: {e.msg}")
  g.sayAdvisories(commandName, summary.advisories + kept.advisories)
  if overlaps > 0:
    # (last, so that it is not lost among the advisories)
    g.warn overlapText(overlaps)
  if summary.failed > 0 or afterFailed: exitFailure else: exitOk

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch import ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch import", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch import", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  runImport(
    g,
    p.paths,
    ImportOptions(
      steps: g.extensions.get(importStepPoint),
      quiet: p.quiet,
      slow: p.slow,
      jobs: p.jobs.get(defaultJobs()),
    ),
  )
