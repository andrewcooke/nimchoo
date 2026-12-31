## Small helpers that only tests need (they used to be in src/): a sink that ignores download events, a run of the
## importer whose plain output is collected, the import of one file with a profile already in hand, a context for a
## contribution to `importer/after` with no display, and the tags of an activity.

import std/options
import ./env # (first: a test program answers `--inflate` as nch does)
import nimchoo/core/[errors, globals, ids, line]
import nimchoo/pkg/library/hashing/hashing
import nimchoo/pkg/library/ui/vocabulary
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/resource/download/fetch
import nimchoo/pkg/format/fit/model
import nimchoo/pkg/spine/importer/[batch, events, importer, readers, sinks, steps]
import nimchoo/pkg/spine/series/step
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/step as upkeepStep
import nimchoo/pkg/activity/tags/tag
import ./[rides, styles]

type Report* = ref object
  ## The plain output of a whole run, collected instead of printed.
  lines*, stderr*: seq[string]
  imported*, duplicates*, unchanged*, failed*, known*, advisories*: int

proc silent*(): fetch.Sink =
  ## A sink that ignores every event.
  result = proc(ev: DownloadEvent) {.closure, raises: [].} =
    discard

proc reportSink(report: Report, quiet: bool): events.Sink =
  ## Collect the plain lines into `report`.
  result = proc(ev: ImportEvent) {.closure, raises: [].} =
    let lines = plainLines(ev, quiet)
    report.lines.add lines.stdout.texts
    report.stderr.add lines.stderr.texts
    if ev.kind == evFinish:
      report.imported = ev.summary.imported
      report.duplicates = ev.summary.duplicates
      report.unchanged = ev.summary.unchanged
      report.failed = ev.summary.failed
      report.known = ev.summary.known
      report.advisories = ev.summary.advisories

proc importReport*(
    st: Session, targets: seq[string], opts: ImportOptions = ImportOptions()
): Report =
  ## `importPaths`, with the plain output collected in a Report.
  result = Report()
  discard importPaths(st, targets, opts, reportSink(result, opts.quiet))

proc importFile*(
    s: Session,
    p: Profile,
    name: string,
    data: seq[byte],
    ws: var seq[Warning],
    steps: seq[ImportStep] = @[seriesStep],
    labels: seq[PathLabel] = @[],
): ImportResult {.raises: [FitError, ImportError, StoreError, ProfileError, XlsxError].} =
  ## Import the FIT file `data` (called `name` in the database) for the store's user, as a batch does one file: nothing
  ## is written unless the whole file imports, and a file already imported (the same content) is recognised by its hash.
  ## Warnings are added to `ws`.  The steps are `series`' (the positions and the other readings) unless others are
  ## given.
  let digest = sha256Hex(data)
  let known = knownFile(s, digest)
  if known.isSome:
    return ImportResult(fileId: known.get) # (nothing is written)
  writeDecoded(
    s, name, digest, decodeFile(readersOf(p), fmFit, data, ws), steps, labels
  )

proc noShow(p: Progress) {.raises: [].} =
  discard

proc noSay(line: Line) {.raises: [].} =
  discard

func quietContext*(g: Globals): StepContext =
  ## A context with no display, for a contribution to `importer/after` run where there is none: the settings are `g`'s.
  StepContext(g: g, command: "test", show: noShow, say: noSay)

proc tagsOf*(st: Store, activity: ActivityId): seq[Tag] {.raises: [StoreError].} =
  ## The tags of the activity, in order.
  for t in st.db.query(
    string,
    "select tag from tagged where activity_id = :activity order by tag",
    activity = activity,
  ):
    result.add Tag(t)

proc addTag*(
    db: DbConn, activity: ActivityId | int64, text: string
) {.raises: [StoreError].} =
  ## Give the activity the tag `text` (which must be one).
  discard db.addTags(ActivityId(activity), [parseTag(text).tag.get])
