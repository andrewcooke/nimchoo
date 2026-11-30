## `nch import`: put the activities of FIT files into the database, and name them.  When it is done the packages that
## asked (the point `afterImport`) do their part: `selection` makes the new activities the selection.  (The module is
## not called `import` because that is a Nim keyword.)

import std/[cpuinfo, options]
import ../../core/[errors, extension, globals, logfile]
import ../db/[statement, store]
import ../download/fetch
import ../names/open
import ../ui/[live, style, vocabulary]
import ../util/args/[args, usage]
import ../user/session
import ./cmdname
export cmdname
import ./[after, batch, channel, display, events, logsink, naming, params, sinks]
import ../ui/units

const
  synopsis = "usage: nch [--db PATH] [--user NAME] import [-q] [--slow] [-j N] PATH..."
  intro = @[
    ~"Put the activities in FIT files into the database.  Each PATH is a file, or a directory that is searched (recursively, following symbolic links) for *.fit files.  A file whose path, size and modification time are as when it was last looked at is skipped without being read (this includes files that could not be imported); a file that cannot be imported is reported and the others carry on.  What happened is written to the log (see `nch log --help`).  The new activities are then named, from the places they went through (the names are downloaded the first time they are needed).  The activities added become your selection, ready for `nch climbs` or `nch map` (if nothing was added the selection is left as it was).",
    ~"A PATH can be a template that gives tags: in a part of it (between two /), `{{name}}` catches text that becomes the tag `name:TEXT`, `{{}}` text that is the tag itself, and `*` matches any text and gives no tag.  `nch import ~/fit/bike/{{bike}}` imports every file under ~/fit/bike/cotic with the tag `bike:cotic`, and so on for each directory there; `nch import '~/fit/{{bike}}/*/{{}}.fit'` gives `bike:...` from the directory and the file's name as a tag (quoted, so that the shell leaves the `*` alone).  What cannot be a tag (a space, a dot) is a warning, and the file is imported without it.  Every activity also has its sport as a tag (`sport:cycling:road`).  Tags are given only to files imported for the first time: a file already in the database keeps the tags it has.",
  ]

proc options*(g: Globals): seq[OptDoc] {.nimcall, raises: [].} =
  ## The options of `nch import`, described (for tab completion).
  importSpec().docs

proc usageText*(width: int): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to `width`.
  usageOf(synopsis, width, intro, importSpec().docs)

{.push raises: [].}

const maxDefaultJobs = 8

proc defaultJobs(): int =
  ## The number of threads to read and decode files with: the number of processors, but not more than 8.
  min(max(1, countProcessors()), maxDefaultJobs)

proc newestActivity(st: Store): int64 {.raises: [StoreError].} =
  ## The highest activity id there is (0 if none): what is imported after it is new.
  st.db.scalar(int64, "select coalesce(max(id), 0) from activity")

proc newActivities(
    st: Session, after: int64
): seq[ActivityId] {.raises: [StoreError].} =
  ## The activities of this user added after the activity `after`: what this import made.
  st.db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where a.id > :after and f.user_id = :userId order by a.id""",
    after = after,
    userId = st.userId,
  )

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
  var before = 0'i64
  try:
    before = newestActivity(st)
  except StoreError as e:
    return failure(g, "nch import", e.msg)
  let summary = importPaths(st, targets, opts, sink)
  # the activities without a name (these, and any from before the names existed) are named now: the names are decided
  # in the run that imports, or the command says why not
  var namingFailed = false
  try:
    let todo = pending(st).len
    if todo > 0:
      let names = openNames(
        g,
        st,
        commandName,
        proc(line: Line) {.closure, raises: [].} =
          g.show(osErr, line),
      )
      if names.isSome:
        # (a spinner while it goes on, on a terminal; the downloads it makes are said by their own lines)
        let tell = names.get.dl.sink
        let what = counted(todo, "activity", "activities")
        tell(DownloadEvent(kind: deWorking, label: "naming " & what))
        var told = false
        defer:
          if not told:
            tell(DownloadEvent(kind: deWorkDone)) # (it failed: the line goes)
        let counts = ensureActivityNames(st, names.get)
        told = true
        let gps = counts.gpsErrorCount
        tell(
          DownloadEvent(
            kind: deWorkDone, message: "named " & what & ": " & counts.detailText
          )
        )
        for e in counts.gpsErrors:
          g.log.log(
            lvWarn,
            commandName,
            leAdvisory,
            e.where & "  " & counted(e.searches, "search", "searches") &
              " for a place not made: positions too far apart (GPS errors)",
          )
        g.log.log(
          lvInfo,
          commandName,
          leDone,
          "named " & counted(counts.total, "activity", "activities") & ": " &
            counts.detailText,
        )
  except StoreError, DownloadError:
    namingFailed = true
    discard failure(
      g,
      "nch import",
      ~"{getCurrentExceptionMsg()} (the activities are imported; they are named by the next `nch import`)",
    )
  # what the packages that asked do with the new activities (the selection is made of them)
  try:
    let ids = newActivities(st, before)
    if ids.len > 0:
      for step in g.extensions.get(afterImport):
        # what follows the work of a step that takes a while: two live lines on a terminal, nothing otherwise.  The display is
        # made when the first frame is wanted; if it is never drawn (a short run) nothing stays.
        var live: Option[Live]
        var drawn = false
        let show = proc(lines: seq[Line], final: bool) {.closure, raises: [].} =
          if opts.quiet or not canLive():
            return
          if live.isNone:
            live = some(newTerminalLive(paintOf(g, osErr)))
          if final:
            if drawn:
              live.get.keep(lines)
            else:
              live.get.finish()
            live = none(Live)
          elif live.get.due():
            drawn = true
            live.get.show(lines)
        try:
          let ctx = AfterContext(
            g: g,
            show: show,
            say: proc(line: Line) {.closure, raises: [].} =
              g.showAll(osErr, @[line]),
          )
          for said in step.run(st, ids, ctx):
            g.log.log(lvInfo, commandName, leSaved, said.text)
            if not opts.quiet:
              g.done(~"<{said.style} {said.text}>")
        except StoreError, DownloadError:
          if live.isSome:
            live.get.finish() # (the display of a step that stopped)
          discard failure(
            g,
            "nch import",
            ~"{step.failed} (the activities are imported): {getCurrentExceptionMsg()}",
          )
  except StoreError as e:
    discard failure(g, "nch import", ~"the new activities could not be listed: {e.msg}")
  if summary.failed > 0 or namingFailed: exitFailure else: exitOk

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch import ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.textWidth(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch import", usageText(g.textWidth(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch import", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  runImport(
    g,
    p.paths,
    ImportOptions(
      steps: g.extensions.get(importStep),
      quiet: p.quiet,
      slow: p.slow,
      jobs: p.jobs.get(defaultJobs()),
    ),
  )
