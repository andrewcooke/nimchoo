## The command line of `nch cache`, parsed.  Pure.

import std/strutils
import ../../library/args/args
import ./files

{.push raises: [].}

type
  CacheAction* = enum
    caShow ## say what is in the cache, by kind
    caList ## list the files of some kinds
    caDelete

  Params* = object
    case action*: CacheAction
    of caShow:
      discard
    of caList, caDelete:
      kinds*: seq[Kind] ## what to list or delete (`all` is all of them)
      everything*: bool ## delete the author's files too (with `caDelete`)

  Raw = object ## what the options fill in
    help, all, everything: bool
    kinds: seq[Kind]

proc takeKinds(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  for v in values:
    var k: Kind
    if v.toLowerAscii == "all":
      p.all = true
    elif parseKind(v, k):
      if k notin p.kinds:
        p.kinds.add k
    else:
      return refuse(~"no such kind of cache file: {v} ({kindNames()}, or all)")
  fine

func cacheSpec*(): Spec[Raw] =
  ## The options of `nch cache`, and its modes (one for each `CacheAction`).
  Spec[Raw](
    modes: @[
      caShow: mode("", ~"say what is in the cache"),
      caList: mode("KIND...", ~"list the files of those kinds"),
      caDelete: mode(
        "--delete KIND... [--everything]",
        ~"delete the files of those kinds (your own too, with `--everything`)",
      ),
    ],
    opts: @[
      listOption[Raw](
        ["--delete"],
        takeKinds,
        "KIND...",
        ~"delete the files of those kinds (or `all`) that the program made, fetched or unpacked; your own files in `system/` (changed or added) are kept",
        completion = Completion(kind: ckWords, words: kindWords()),
      ),
      flag(
        Raw,
        ["--everything"],
        everything,
        ~"delete your own files in `system/` too: they cannot be made again",
      ),
      helpFlag(Raw),
    ],
    positionalDoc: PositionalDoc(
      name: "KIND", completion: Completion(kind: ckWords, words: kindWords())
    ),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeKinds(p, "KIND", @[arg]),
  )

func finish(mode: CacheAction, raw: Raw): Parsed[Params] =
  ## The parameters of the mode found.
  var kinds = raw.kinds
  if raw.all:
    kinds = @[]
    for k in Kind:
      kinds.add k
  case mode
  of caShow:
    parsedOk(Params(action: caShow))
  of caList:
    parsedOk(Params(action: caList, kinds: kinds))
  of caDelete:
    parsedOk(Params(action: caDelete, kinds: kinds, everything: raw.everything))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes.
  parseModes(args, cacheSpec(), Raw(), finish)
