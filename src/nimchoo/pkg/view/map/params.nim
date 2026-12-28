## The command line of `nch map`, parsed.  Pure.  `nch map [SUBJECT]`: the subject is what the map is of (the view's
## default, `defaultSubject` of its command, if it is left out); `--frames` says which frames `--file` makes, and
## `--frame` which one the worker makes for the page; which names exist is the registry's to say (`subject/subjects`,
## `map/frames`), so the command checks them, not the parser.  `--frame` is in the worker's mode, so it may be in the
## page's address (`/map/activities?frame=heat`): the list of what a page may be given is made from the modes
## (`web/request.pageOf`).

import std/options
import ../../library/args/args
import ../../resource/web/webopts
import ../../registry/subject/[subjects, views]
import ./frames

{.push raises: [].}

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    asked*: Asked ## the subject and frames

  Raw = object ## what the options fill in
    help: bool
    asked: AskedArgs
    web: WebArgs

func mapSpec*(): Spec[Raw] =
  ## The options of `nch map`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes:
      webModes("[SUBJECT]", file = "[--frames FRAME...]", worker = "[--frame FRAME]"),
    opts:
      frameOptions(Raw, mapFramePoint) &
      webOptions(Raw, web, "the map", "a GeoJSON file for each frame") & @[
        helpFlag(Raw)
      ],
    positionalDoc: subjectDoc(mapFramePoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.asked.subjects, arg),
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  let web = webParams(mode, raw.web)
  if web.kind != pkOk:
    return problemWith[Params](web.why)
  parsedOk(Params(web: web.params, asked: askedOf(raw.asked)))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, mapSpec(), Raw(web: WebArgs()), finish)
