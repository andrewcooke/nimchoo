## The command line of `nch summary`, parsed.  Pure.  One mode, `[SUBJECT]`: the subject is what the summary is of
## (the view's default, `defaultSubject` of its command, if it is left out); which subjects have sections is the registry's
## to say (`subject/subjects`, `summary/sections`), so the command checks the name, not the parser.

import std/options
import ../../../core/markup
import ../../library/args/args
import ../../registry/subject/[subjects, views]
import ./sections

{.push raises: [].}

type
  Params* = object
    subject*: Option[string] ## none: the default subject

  SummaryMode = enum ## its one mode
    smShow

  Raw = object ## what the options fill in
    help: bool
    subject: seq[string] ## (at most one: the mode says so)

func summarySpec*(): Spec[Raw] =
  ## The options of `nch summary`, and its mode.
  Spec[Raw](
    modes: @[mode("[SUBJECT]", ~"the selection, one thing at a time")],
    opts: @[helpFlag(Raw)],
    positionalDoc: subjectDoc(summarySectionPoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.subject, arg),
  )

func finish(mode: SummaryMode, raw: Raw): Parsed[Params] =
  ## The parameters (of the one mode).
  parsedOk(
    Params(subject: (if raw.subject.len == 1: some(raw.subject[0])
      else: none(string)))
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in its one mode.
  parseModes(args, summarySpec(), Raw(), finish)
