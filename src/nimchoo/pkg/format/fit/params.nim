## The command line of `nch fit`, parsed.  Pure.

import std/options
import ../../library/args/args

{.push raises: [].}

type
  Params* = object
    file*: string ## the FIT file to read
    csv*: bool ## SDK-format CSV, not text
    profile*: Option[string] ## the profile to use instead of the system standard

  FitMode = enum ## its one mode
    fmRead

  Raw = object ## what the options fill in
    help, csv: bool
    profile: string
    file: string ## (exactly one: the mode says so)

func fitSpec*(): Spec[Raw] =
  ## The options of `nch fit`, and its mode; the file is the positional argument.
  Spec[Raw](
    modes: @[mode("[--csv] [--profile PATH] FILE", ~"print the messages of a FIT file")],
    opts: @[
      flag(
        Raw, ["--csv"], csv, ~"SDK-format CSV (including definitions) instead of text"
      ),
      text(
        Raw,
        ["--profile"],
        profile,
        "PATH",
        ~"use this Profile.xlsx instead of system standard",
        completion = Completion(kind: ckFile),
      ),
      helpFlag(Raw),
    ],
    positionalDoc: PositionalDoc(name: "FILE", completion: Completion(kind: ckFile)),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      p.file = arg
      fine,
  )

func finish(mode: FitMode, raw: Raw): Parsed[Params] =
  parsedOk(
    Params(
      file: raw.file,
      csv: raw.csv,
      profile: (if raw.profile.len > 0: some(raw.profile)
      else: none(string)),
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in its one mode.
  parseModes(args, fitSpec(), Raw(), finish)
