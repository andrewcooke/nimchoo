## `nch fit`: read a FIT file and dump it as text or as SDK-format CSV.  The text, a message a line, is shown in the window
## with `-w` when it does not fit (`ui/pager`); the CSV, for programs, is printed as it is.

import std/[options, sequtils, strutils, times]
import ../../../core/[errors, globals]
import ../../library/args/[args, usage]
import ../../library/bytes/bytes
import ../../library/ui/[laidout, pager]
import ../../library/warnings/warnings
import ./[csvout, default, load, model, params, reader, records, time]

{.push raises: [].}

const
  commandName* = "fit" ## what the user types after `nch`
  headOptions* = hoNone ## which of `--db` and `--user`, before the command, it reads
  intro = @[~"Read a FIT file and print its messages."]

proc args*(g: Globals): ArgsDoc {.nimcall, raises: [].} =
  ## The arguments of `nch fit`, described (for tab completion).
  fitSpec().argsDoc

proc usageText*(room: Room): seq[Line] =
  ## The usage: the synopsis, the introduction and the options, wrapped to the room.
  usageOf(commandName, headOptions, fitSpec().argsDoc, room, intro)

const isoFormat = "yyyy-MM-dd'T'HH:mm:ss"

proc fitText(v: int64, zulu: bool): string =
  ## A FIT time as text; a number that cannot be a time (the field may be declared wider than 32 bits) as the number.
  if not isFitTime(FitTime(v)):
    return $v
  fitToTime(FitTime(v)).utc.format(isoFormat) & (if zulu: "Z" else: "")

const noValue = "-"
  ## an element of an array that has no value (one at the end is not shown)

proc elementText(p: Profile, r: Record, f: FieldValue, i: int): string =
  ## An element of a field.  (Not nested in `textValue`: a nested proc keeps a copy of the parameters it uses, and the
  ## profile is large.)
  case f.kind
  of vkInt:
    if f.ints[i].isNone:
      return noValue
    let v = f.ints[i].get
    case f.typeName
    of "date_time":
      fitText(v, true)
    of "local_date_time":
      fitText(v, false)
    of "timestamp_16":
      if r.timestamp.isSome: # the record's expanded time, not the raw bits
        fitText(int64(r.timestamp.get), true)
      else:
        $v
    else:
      valueName(p, f, i)
  of vkFloat:
    if f.floats[i].isNone:
      noValue
    else:
      $f.floats[i].get
  of vkString:
    f.strings[i]

proc textValue(p: Profile, r: Record, f: FieldValue): string =
  ## The elements of a field joined with `|`; those with no value as `noValue`, except at the end, where they are left
  ## out (an array's unused slots).
  func shown[T](xs: seq[Option[T]]): int =
    result = xs.len
    while result > 0 and xs[result - 1].isNone:
      dec result

  let n =
    case f.kind
    of vkInt:
      shown(f.ints)
    of vkFloat:
      shown(f.floats)
    of vkString:
      f.strings.len
  for i in 0 ..< n:
    if i > 0:
      result.add '|'
    result.add elementText(p, r, f, i)

proc textLine(p: Profile, r: Record): string =
  ## `name: field=value units  field=value units ...`
  result = (if r.name.len == 0: "unknown(" & $r.number & ")" else: r.name) & ":"
  for i, f in r.fields:
    result.add(if i == 0: " " else: "  ")
    let name =
      if f.name.len == 0:
        "?" & (if f.number.isSome: $f.number.get else: "")
      elif f.dev:
        "dev." & f.name
      else:
        f.name
    result.add name & "=" & textValue(p, r, f)
    if f.units.len > 0 and
        f.typeName notin ["date_time", "local_date_time", "timestamp_16"]:
      result.add " " & f.units

proc renderInto*(
    p: Profile,
    data: seq[byte],
    csv: bool,
    lines: var seq[string],
    warnings: var seq[Warning],
) {.raises: [FitError].} =
  ## Append the lines for `data` to `lines` and any warnings to `warnings`.
  ## If reading fails part way, what was read before the error is kept.
  var r = initReader(p, data)
  try:
    for ev in r.events(p):
      if csv:
        lines.add csvLine(ev)
      elif ev.kind == evRecord:
        lines.add textLine(p, ev.record)
  finally:
    warnings.add r.warnings

func about(path, msg: string): string =
  ## A message about the file at `path`, which names it (unless it already does).
  if path in msg:
    msg
  else:
    path & ": " & msg

proc run*(g: Globals, args: seq[string]): int {.raises: [].} =
  ## Entry point for `nch fit ARGS`; returns the exit status.  (It does not use
  ## the database, so ignores the global options.)
  let parsed = parseArgs(args)
  case parsed.kind
  of pkHelp:
    g.showAll osOut, usageText(g.room(osOut))
    return exitOk
  of pkProblem:
    return usageError(g, "nch fit", usageText(g.room(osErr)), parsed.why)
  of pkUnit:
    return unitRetry(g, "nch fit", parsed.fix, run)
  of pkOk:
    discard
  let (csv, file) = (parsed.params.csv, parsed.params.file)
  var
    lines: seq[string]
    warnings: seq[Warning]
    problem = ""
  try:
    let p =
      try:
        if parsed.params.profile.isSome:
          loadProfile(parsed.params.profile.get)
        else:
          let d = defaultProfile()
          if d.problem.isSome:
            g.warn d.problem.get
          d.profile
      except NchError, IOError:
        return
          failure(g, "nch fit", ~"cannot use the profile: {getCurrentExceptionMsg()}")
    try:
      renderInto(p, readBytes(file), csv, lines, warnings)
    except FitError as e:
      problem = about(file, e.msg) # report it after the output so far
  except NchError as e:
    return failure(g, "nch fit", e.msg)
  except IOError as e:
    return failure(g, "nch fit", about(file, e.msg))
  except OSError as e:
    return failure(g, "nch fit", about(file, e.msg))
  if csv: # (for programs: as it is)
    try:
      for l in lines:
        stdout.write l & "\n"
    except IOError as e:
      return failure(g, "nch fit", ~"cannot write the output: {e.msg}")
  else:
    let shown = lines.mapIt(plain(it))
    g.showText(
      proc(room: Room): Laid =
        textOf(shown, room),
      none(Line),
    )
  for w in warnings:
    g.warn ~"offset {w.offset}: {w.msg}"
  if problem.len > 0:
    failure(g, "nch fit", problem)
  else:
    exitOk
