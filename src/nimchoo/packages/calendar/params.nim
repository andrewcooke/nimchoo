## The command line of `nch calendar`, parsed.  Pure.  One mode, `[SUBJECT] [--detail N] [--shade NAME]`: the subject is
## what the calendar is of (the view's default, its command's `defaultSubject`, if it is left out); which subjects and shades exist is the registry's to say
## (`subject/subjects`, `calendar/shades`), so the command checks the names, not the parser.

import std/[options, strutils]
import ../../core/[extension, globals]
import ../util/args/args
import ../subject/[subjects, views]
import ../../core/errors
import ./[calendar, frames]

{.push raises: [].}

type
  Params* = object
    detail*: Option[Detail] ## none: as the shade asks (`--detail`)
    shade*: Option[string] ## `--shade NAME`
    subject*: Option[string] ## none: the default subject

  CalendarMode = enum ## its one mode
    cmShow

  Raw = object ## what the options fill in
    help: bool
    detail: Option[Detail]
    shade: string
    subject: seq[string] ## (at most one: the mode says so)

func completeShades(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the shades that start with what is typed.
  for s in g.extensions.get(calendarShadePoint):
    if s.name.startsWith(typed):
      result.add s.name

proc completeSubjects(
    g: Globals, typed: string
): seq[string] {.nimcall, raises: [StoreError].} =
  ## The subjects that have frames for a calendar: what the shell may offer for SUBJECT.
  subjectsWith(g, calendarFramePoint, typed)

func calendarSpec*(): Spec[Raw] =
  ## The options of `nch calendar`, and its mode.
  Spec[Raw](
    modes:
      @[mode("[SUBJECT] [--detail N] [--shade NAME]", ~"the subject on a calendar")],
    opts: @[
      custom(
        Raw,
        ["--detail"],
        true,
        "N",
        ~"which months: 1, those with a marked day; 2, every month from the first to the last; 3, every month from the first to this one (default: 3 for the shades that are curves, fitness, fatigue and form; else 1)",
        body = (
          block:
            case value
            of "1":
              p.detail = some(dtData)
            of "2":
              p.detail = some(dtRange)
            of "3":
              p.detail = some(dtToNow)
            else:
              return refuse(~"`{name}` is 1, 2 or 3 (not '{value}')")
            fine
        ),
      ),
      text(
        Raw,
        ["--shade"],
        shade,
        "NAME",
        ~"colour the background of each day by a value (see the table below): by the theme's stops NAME-0 (the lowest shown) ... NAME-1 (the highest), or default-0 ... default-1.  Needs colour",
        completion = completesFrom(completeShades),
        valid = isWord,
      ),
      helpFlag(Raw),
    ],
    positionalDoc:
      PositionalDoc(name: "SUBJECT", completion: completesFrom(completeSubjects)),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.subject, arg),
  )

func finish(mode: CalendarMode, raw: Raw): Parsed[Params] =
  ## The parameters (of the one mode).
  if raw.shade.len > 0 and not isWord(raw.shade):
    return problemWith[Params](~"'{raw.shade}' is not a name of a shade")
  parsedOk(
    Params(
      detail: raw.detail,
      shade: (if raw.shade.len > 0: some(raw.shade) else: none(string)),
      subject: (if raw.subject.len == 1: some(raw.subject[0])
      else: none(string)),
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in its one mode.
  parseModes(args, calendarSpec(), Raw(), finish)
