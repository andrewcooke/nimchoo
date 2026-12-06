## Small helpers that only tests need (they used to be in src/): a sink that ignores download events, a run of the
## importer whose plain output is collected, the import of one file with a profile already in hand, a context for a
## contribution to `importer/after` with no display, and the tags of an activity.

import std/options
import ./env # (first: a test program answers `--inflate` as nch does)
import nimchoo/pkg/spine/user/session
import nimchoo/core/globals
import nimchoo/core/ids
import nimchoo/core/line
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/resource/db/store
import nimchoo/pkg/spine/importer/after
import nimchoo/pkg/activity/tags/tag
import nimchoo/pkg/library/hashing/hashing
import nimchoo/pkg/resource/download/fetch
import ./styles
import nimchoo/pkg/spine/importer/channel
import nimchoo/core/errors
import nimchoo/pkg/spine/importer/sinks
import nimchoo/pkg/spine/importer/batch
import nimchoo/pkg/spine/importer/events
import nimchoo/pkg/spine/importer/importer
import nimchoo/pkg/format/fit/model
import nimchoo/pkg/library/warnings/warnings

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
    steps: seq[ImportStep] = @[],
    labels: seq[PathLabel] = @[],
): ImportResult {.raises: [FitError, ImportError, StoreError, ProfileError, XlsxError].} =
  ## Import the FIT file `data` (called `name` in the database) for the store's user, as a batch does one file: nothing is
  ## written unless the whole file imports, and a file already imported (the same content) is recognised by its hash.
  ## Warnings are added to `ws`.
  let digest = sha256Hex(data)
  let known = knownFile(s, digest)
  if known.isSome:
    return ImportResult(outcome: ioDuplicate, fileId: known.get)
  writeDecoded(
    s, name, digest, decodeFile(p, data, channelsOf(steps), ws), steps, labels
  )

proc noShow(lines: seq[Line], final: bool) {.raises: [].} =
  discard

proc noSay(line: Line) {.raises: [].} =
  discard

func quietContext*(g: Globals): AfterContext =
  ## A context with no display, for a contribution to `importer/after` run where there is none: the settings are `g`'s.
  AfterContext(g: g, show: noShow, say: noSay)

proc tagsOf*(st: Store, activity: ActivityId): seq[Tag] {.raises: [StoreError].} =
  ## The tags of the activity, as they were given, in order.
  for t in st.db.query(
    string,
    "select tag from activity_tag where activity_id = :activity order by folded",
    activity = activity,
  ):
    result.add Tag(t)
