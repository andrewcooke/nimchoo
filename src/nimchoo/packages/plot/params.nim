## The command line of `nch plot`, parsed.  Pure.  `nch plot [SUBJECT]`: the subject is what the plot is of (the view's default, `defaultSubject` of its command,
## if it is left out); `--after` and `--before` say the span of time, and may be in the page's address
## (`/plot/ff?after=2026-01-01`); `--frames` says which frames `--file` makes, and `--frame` which one the worker makes for
## the page (with `--activity`, for which activity, when the subject's frames are over the time of one).  Which subjects and frames exist is the registry's to say (`subject/subjects`, `plot/frames`), so the command
## checks the names, not the parser.

import std/[options, strutils, times]
import ../../core/[extension, globals]
import ../util/args/args
import ../subject/[subjects, views]
import ../../core/errors
import ../web/[request, webopts]
import ./frames

{.push raises: [].}

const secondsPerDay = 86400'i64

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    firstDay*, lastDay*: Option[int64]
      ## the first and the last day shown (`--after D`: D; `--before D`: the day before D), each a calendar date, as Unix
      ## seconds at its start in UTC (a day of the user's timezone)
    asked*: Asked ## the subject and frames
    activity*: Option[int64]
      ## for the page, with `--frame`: the activity it is made for (`&activity=123`), when the frames are of one

  Raw = object ## what the options fill in
    help: bool
    asked: AskedArgs
    activity: Option[int64]
    firstDay, lastDay: Option[int64]
    web: WebArgs

proc parseDay*(s: string): Option[int64] =
  ## `2018-08-27`, as the start of that day in UTC (the form of `Params.firstDay`).
  if s.len != 10:
    return
  try:
    return some(parse(s, "yyyy-MM-dd", utc()).toTime.toUnix)
  except TimeParseError, ValueError:
    discard

func isNumber(value: string): bool =
  ## A whole number, as the number of an activity is written.
  value.len in 1 .. 18 and value.allCharsInSet(Digits)

const aDay = check(day, "a day, like 2018-08-27")
  ## the values of `--after` and `--before`

func plotSpec*(): Spec[Raw] =
  ## The options of `nch plot`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes: webModes(
      "[SUBJECT] [--after DAY] [--before DAY]",
      file = "[--frames FRAME...]",
      worker = "[--frame FRAME [--activity N]]",
    ),
    opts:
      @[
        custom(
          Raw,
          ["--after"],
          true,
          "DAY",
          ~"show from the start of that day, like 2018-08-27 (default: as early as there are data)",
          valid = aDay,
          body = (
            block:
              let d = parseDay(value)
              if d.isNone:
                return valueIs(name, aDay.what, value)
              p.firstDay = d
              fine
          ),
        ),
        custom(
          Raw,
          ["--before"],
          true,
          "DAY",
          ~"show up to the start of that day: the day before is the last shown (default: up to the end of today)",
          valid = aDay,
          body = (
            block:
              let d = parseDay(value)
              if d.isNone:
                return valueIs(name, aDay.what, value)
              p.lastDay = some(d.get - secondsPerDay)
              fine
          ),
        ),
      ] & frameOptions(Raw, plotFramePoint) &
      @[
        custom(
          Raw,
          ["--activity"],
          true,
          "N",
          ~"for the page, with `--frame`: make it for this activity (when the frames are of one activity)",
          valid = check(isNumber, "the number of an activity"),
          body = (
            block:
              try:
                p.activity = some(int64(parseBiggestInt(value)))
              except ValueError:
                raiseAssert "`isNumber` has a value of 18 digits at most: " & value
              fine
          ),
        )
      ] & webOptions(Raw, web, "the plot", "a CSV file for each frame") &
      @[helpFlag(Raw)],
    positionalDoc: subjectDoc(plotFramePoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.asked.subjects, arg),
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  if raw.firstDay.isSome and raw.lastDay.isSome and raw.firstDay.get > raw.lastDay.get:
    return problemWith[Params](~"`--after` is not before `--before`")
  let web = webParams(mode, raw.web)
  if web.kind != pkOk:
    return problemWith[Params](web.why)
  parsedOk(
    Params(
      web: web.params,
      asked: askedOf(raw.asked),
      firstDay: raw.firstDay,
      lastDay: raw.lastDay,
      activity: raw.activity,
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, plotSpec(), Raw(web: WebArgs()), finish)
