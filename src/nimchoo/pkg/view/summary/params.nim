## The command line of `nch summary`, parsed.  Pure.  One mode, `[SUBJECT] [--full]`: the subject is what the summary is of
## (the view's default, `defaultSubject` of its command, if it is left out); which subjects have sections is the registry's
## to say (`subject/subjects`, `summary/sections`), so the command checks the name, not the parser.

import std/options
import ../../library/args/args
import ../../registry/subject/[subjects, views]
import ../../../core/markup
import ./sections

{.push raises: [].}

type
  Params* = object
    full*: bool ## every section in full, every selected thing, one after another
    subject*: Option[string] ## none: the default subject

  SummaryMode = enum ## its one mode
    smShow

  Raw = object ## what the options fill in
    help, full: bool
    subject: seq[string] ## (at most one: the mode says so)

func summarySpec*(): Spec[Raw] =
  ## The options of `nch summary`, and its mode.
  Spec[Raw](
    modes: @[mode("[SUBJECT] [--full]", ~"the selection, one thing at a time")],
    opts: @[
      flag(
        Raw,
        ["--full"],
        full,
        ~"every section in full, for every selected thing, printed one after another (what is printed when the output is not a terminal)",
      ),
      helpFlag(Raw),
    ],
    positionalDoc: subjectDoc(summarySectionPoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.subject, arg),
  )

func finish(mode: SummaryMode, raw: Raw): Parsed[Params] =
  ## The parameters (of the one mode).
  parsedOk(
    Params(
      full: raw.full,
      subject: (if raw.subject.len == 1: some(raw.subject[0])
      else: none(string)),
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in its one mode.
  parseModes(args, summarySpec(), Raw(), finish)
