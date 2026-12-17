## The command line of `nch summary`, parsed.  Pure.  One mode, `[SUBJECT] [--all] [--sort KEY... [--reverse]]`: the
## keys are the subject's, so the command reads them, not the parser; the subject is what the summary is of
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
    all*: bool ## every thing of the subject, not its selection
    sortWords*: seq[string]
      ## the keys of `--sort`, as typed (none: the things' own order)
    reverse*: bool ## the worse first

  SummaryMode = enum ## its one mode
    smShow

  Raw = object ## what the options fill in
    help: bool
    all: bool
    sortWords: seq[string]
    reverse: bool
    subject: seq[string] ## (at most one: the mode says so)

func summarySpec*(): Spec[Raw] =
  ## The options of `nch summary`, and its mode.
  Spec[Raw](
    modes: @[
      mode(
        "[SUBJECT] [--all] [--sort KEY... [--reverse]]",
        ~"the selection, one thing at a time",
      )
    ],
    opts: @[
      helpFlag(Raw),
      flag(
        Raw,
        ["--all"],
        all,
        ~"every thing of the subject (but the retired), in its own order (as its command lists them), not the selection",
      ),
      listOption[Raw](
        ["--sort"],
        proc(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
          p.sortWords.add values
          fine,
        "KEY...",
        ~"the things in the order of the KEYs, the first counting most and each the better first: the keys of the subject's command (`nch climbs --sort`, `nch activities --sort`)",
      ),
      flag(
        Raw,
        ["--reverse"],
        reverse,
        ~"the order of `--sort` the other way round, the worse first (those with no value still last)",
      ),
    ],
    positionalDoc: subjectDoc(summarySectionPoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.subject, arg),
  )

func finish(mode: SummaryMode, raw: Raw): Parsed[Params] =
  ## The parameters (of the one mode).
  parsedOk(
    Params(
      subject: (if raw.subject.len == 1: some(raw.subject[0])
      else: none(string)),
      all: raw.all,
      sortWords: raw.sortWords,
      reverse: raw.reverse,
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in its one mode.
  parseModes(args, summarySpec(), Raw(), finish)
