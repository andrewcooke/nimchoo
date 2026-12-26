## The command line of `nch map`, parsed.  Pure.  `nch map [SUBJECT]`: the subject is what the map is of (the view's
## default, `defaultSubject` of its command, if it is left out); `--frames` says which frames `--file` makes, and
## `--frame` which one the worker makes for the page; which names exist is the registry's to say (`subject/subjects`,
## `map/frames`), so the command checks them, not the parser.  `--frame` is in the worker's mode, so it may be in the
## page's address (`/map/activities?frame=heat`), as is `--thing`, for the map of one thing (`?thing=123`: an address
## made by `M` in the summary's window, never typed): the list of what a page may be given is made from the modes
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
    thing*: Option[int64]
      ## for the page: the one thing of the subject the map is of (`?thing=123`); none: its selection

  Raw = object ## what the options fill in
    help: bool
    asked: AskedArgs
    thing: Option[int64]
    web: WebArgs

func mapSpec*(): Spec[Raw] =
  ## The options of `nch map`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes: webModes(
      "[SUBJECT]", file = "[--frames FRAME...]", worker = "[--frame FRAME] [--thing N]"
    ),
    opts:
      frameOptions(Raw, mapFramePoint) &
      @[
        custom(
          Raw,
          ["--thing"],
          "N",
          ~"for the page: the map of this one thing of the subject, in place of its selection (what `M` opens from the window of `nch` alone)",
          valid = check(isNumber, "the number of a thing"),
          body = (p.thing = takeNumber(value); fine),
        )
      ] & webOptions(Raw, web, "the map", "a GeoJSON file for each frame") &
      @[helpFlag(Raw)],
    positionalDoc: subjectDoc(mapFramePoint),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.asked.subjects, arg),
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  let web = webParams(mode, raw.web)
  if web.kind != pkOk:
    return problemWith[Params](web.why)
  parsedOk(Params(web: web.params, asked: askedOf(raw.asked), thing: raw.thing))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, mapSpec(), Raw(web: WebArgs()), finish)
