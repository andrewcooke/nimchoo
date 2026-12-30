## The command line of `nch plot`, parsed.  Pure.  `nch plot [SUBJECT]`: the subject is what the plot is of (the view's
## default, `defaultSubject` of its command, if it is left out); `--days` says the span of time, and may be in the
## page's address (`/plot/ff?days=2026-01..`); `--frames` says which frames `--file` makes, and `--frame` which one the
## worker makes for the page.  Which subjects and frames exist is the registry's to say (`subject/subjects`,
## `plot/frames`), so the command checks the names, not the parser.

import std/[options, strutils, times]
import ../../../core/[errors, extension, globals]
import ../../library/args/args
import ../../library/ui/clockspans
import ../../resource/cache/cache
import ../../resource/web/webopts
import ../../registry/subject/[subjects, views]
import ./frames

{.push raises: [].}

const secondsPerDay = 86400'i64

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    firstDay*, lastDay*: Option[int64]
      ## the first and the last day shown (`--days`), each a calendar date, as Unix seconds at its start in UTC (a day
      ## of the user's timezone)
    asked*: Asked ## the subject and frames

  Raw = object ## what the options fill in
    help: bool
    asked: AskedArgs
    firstDay, lastDay: Option[int64]
    web: WebArgs

proc dayOf(clock: string): int64 =
  ## The start of a day of a clock's text (`2018-08-27 00:00:00`, as `parseDays` writes it), as Unix seconds in UTC.
  try:
    parse(clock, "yyyy-MM-dd HH:mm:ss", utc()).toTime.toUnix
  except TimeParseError, ValueError:
    raiseAssert "parseDays writes the clock's text: " & clock

func isDays(value: string): bool =
  ## What `--days` reads, and may be in an address (`isOptionValue`).
  isOptionValue(value) and parseDays(value).isSome

const someDays =
  check(isDays, "a day, a month or a year, or a range of them, like 2025-11..2026-02")
  ## the values of `--days`

func plotSpec*(): Spec[Raw] =
  ## The options of `nch plot`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes: webModes(
      "[SUBJECT] [--days DAYS]",
      file = "[--frames FRAME...]",
      worker = "[--frame FRAME]",
    ),
    opts:
      @[
        custom(
          Raw,
          ["--days"],
          "DAYS",
          ~"the days shown: a day (`2025-11-03`), a month (`2025-11`) or a year (`2025`), each the whole of it, or a range of them, `a..b` from the start of `a` to the end of `b` (`2025-11..2026-02`), open at either end (`2025..`, `..2026-02`) (default: as early as there are data, up to the end of today)",
          valid = someDays,
          body = (
            block:
              let span = parseDays(value)
              if span.isNone:
                return valueIs(name, someDays.what, value)
              if span.get.lo.isSome:
                p.firstDay = some(dayOf(span.get.lo.get))
              if span.get.hi.isSome:
                p.lastDay = some(dayOf(span.get.hi.get) - secondsPerDay)
              fine
          ),
        )
      ] & frameOptions(Raw, plotFramePoint) &
      webOptions(Raw, web, "the plot", "a CSV file for each frame") & @[helpFlag(Raw)],
    positionalDoc: subjectDoc(plotFramePoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.asked.subjects, arg),
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  let web = webParams(mode, raw.web)
  if web.kind != pkOk:
    return problemWith[Params](web.why)
  parsedOk(
    Params(
      web: web.params,
      asked: askedOf(raw.asked),
      firstDay: raw.firstDay,
      lastDay: raw.lastDay,
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, plotSpec(), Raw(web: WebArgs()), finish)
