## `nch cache`: the files outside the database (downloads, files unpacked from the program, and the files commands
## make).  With no arguments it says what there is, by kind, and how big; with kinds it lists their files; `--delete
## KIND...` deletes what the program made, fetched or unpacked, and the author's own files too with `--everything`.

import std/[options, sequtils, strutils]
import ../../../core/[ask, globals, logfile, ruled]
import ../../library/args/[args, usage]
import ../../library/ui/[pager, style, units]
import ./[cache, files, params]

{.push raises: [].}

const commandName* = "cache" ## what the user types after `nch`
const headOptions* = hoNone ## which of `--db` and `--user`, before the command, it reads

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch cache`, described (for tab completion).
  cacheSpec().argsDoc

const intro = @[
  ~"Without arguments, say what is in the cache directory, by kind, and how big; with kinds, list their files.  What the program puts in the cache is made again when it is needed, so deleting it loses nothing (and nothing in the database changes; it asks first, as every delete does).  Your own files in `system/` (a theme or a template you changed or added) are told from the program's, shown <em emphasised>, and kept unless `--everything` is given; in the other kinds, changes of yours are not tracked."
]

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction, the options and the kinds, wrapped to the room.
  var kinds: seq[OptDoc]
  for k in Kind:
    kinds.add OptDoc(names: @[$k], help: plain(kindHelp(k)), arity: aFlag)
  usageOf(
    commandName,
    headOptions,
    cacheSpec().argsDoc,
    room,
    intro,
    sections = @[("kinds", optionLines(kinds, room))],
  )

const yoursNote =
  ~"<em emphasised>: holds files of yours (changed or added), which `--delete` keeps"

func untracked*(kinds: openArray[Kind]): Option[Line] =
  ## The warning for kinds whose files of the author's are not told apart, if any are among `kinds`.
  var names: seq[string]
  for k in kinds:
    if not k.tracked:
      names.add $k
  if names.len == 0:
    return none(Line)
  some(
    ~"changes of yours to the files of " & codeList(names) &
      ~" are not tracked: `--delete` deletes them with the rest"
  )

func emIf(yes: bool): seq[StyleName] =
  if yes:
    @[styleName"em"]
  else:
    @[]

proc summaryListed*(dir: string): Tabled =
  ## What `nch cache` shows: where the cache is, and a row for each kind (emphasised if it holds files of the author's),
  ## with a note on the emphasis if a row has it.
  result.before.add ~"the cache is in <file {dir}>"
  var cells: seq[seq[Line]]
  var styles: seq[seq[StyleName]]
  for k in Kind:
    let u = useOf(dir, k)
    cells.add @[
      plain($k),
      plain(
        if u.count == 0:
          "-"
        else:
          count(u.count)
      ),
      plain(
        if u.count == 0:
          "-"
        else:
          humanBytes(u.bytes)
      ),
    ]
    styles.add emIf(u.authors > 0)
  result.table = proc(room: Room): seq[Line] =
    ruled(@["kind", "files", "size"], cells, room, right = {1, 2}, rowStyles = styles)
  if styles.anyIt(it.len > 0):
    result.after.add yoursNote

proc filesListed*(dir: string, kinds: seq[Kind]): Tabled =
  ## What `nch cache KIND...` shows: where the cache is, and the files of those kinds, from the top of the cache
  ## directory, the author's emphasised (with a note if there are any).
  result.before.add ~"the cache is in <file {dir}>"
  result.table = proc(room: Room): seq[Line] =
    @[]
  var files: seq[CachedFile]
  for k in kinds:
    files.add cachedFiles(dir, k)
  if files.len == 0:
    result.after.add plain("no files")
    return
  var cells: seq[seq[Line]]
  var styles: seq[seq[StyleName]]
  for f in files:
    cells.add @[~"<file {f.path}>", plain(humanBytes(f.bytes))]
    styles.add emIf(f.authors)
  result.table = proc(room: Room): seq[Line] =
    ruled(@["file", "size"], cells, room, right = {1}, rowStyles = styles)
  if files.anyIt(it.authors):
    result.after.add ~"<em emphasised>: files of yours (changed or added), which `--delete` keeps"

func authorsFiles(files: seq[CachedFile]): seq[string] =
  for f in files:
    if f.authors:
      result.add f.path

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch cache ARGS`; returns the exit status.
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch cache", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch cache", parsed.fix, run)
  of pkOk:
    discard
  let p = parsed.params
  let dir = cacheDir()
  if dir.isNone:
    return failure(g, "nch cache", noCacheDir)
  case p.action
  of caShow:
    let warning = untracked(Kind.toSeq)
    if warning.isSome:
      g.warn warning.get
    g.showTabled(summaryListed(dir.get))
    return exitOk
  of caList:
    let warning = untracked(p.kinds)
    if warning.isSome:
      g.warn warning.get
    g.showTabled(filesListed(dir.get, p.kinds))
    return exitOk
  of caDelete:
    discard
  var would: seq[string]
  var yours: seq[string]
  var deleting = 0
  for k in p.kinds:
    let files = cachedFiles(dir.get, k)
    yours.add authorsFiles(files)
    let gone = (if p.everything: files else: files.filterIt(not it.authors))
    deleting += gone.len
    would.add $k & ": " & describe(useOf(gone))
  let kept =
    if p.everything or yours.len == 0:
      ""
    else:
      " (keeping " & counted(yours.len, "file", "files") & " of yours)"
  if deleting == 0:
    g.done(plain("nothing to delete: " & would.join("; ") & kept))
    return exitOk
  let theirs =
    if p.everything and yours.len > 0:
      ", including " & counted(yours.len, "file", "files") &
        " of yours, which cannot be made again: " & yours.join(", ")
    else:
      kept
  let refused =
    askDelete(g, would.join("; ") & " from " & dir.get & theirs, parsed.yOrN)
  if refused.isSome:
    return refused.get
  var what: seq[string]
  for k in p.kinds:
    what.add $k & ": " & describe(deleteKind(dir.get, k, p.everything))
  let text = what.join("; ")
  g.log.log(lvInfo, commandName, leDeleted, text & " from " & dir.get)
  sayDeleted(g, "deleted " & text)
  if not p.everything and yours.len > 0:
    var line = ~"kept " & plain(counted(yours.len, "file", "files")) & ~" of yours: "
    for i, y in yours:
      if i > 0:
        line.add span(", ")
      line.add ~"<file {y}>"
    g.show(osOut, line & ~" (`--everything` deletes them too)")
  exitOk
