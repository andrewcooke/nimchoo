## The command line of `nch map`, parsed.  Pure.  `nch map [SUBJECT]`: the subject is what the map is of (the view's
## default, `defaultSubject` of its command, if it is left out); `--frames` says which frames `--file` makes, and
## `--frame` which one the worker makes for the page; which names exist is the registry's to say (`subject/subjects`,
## `map/frames`), so the command checks them, not the parser.  `--frame` is in the worker's mode, so it may be in the
## page's address (`/map/activities?frame=heat`), as is `--things`, those ticked on it: the list of what a page may be
## given is made from the modes (`web/request.pageOf`).

import std/[options, sequtils, strutils]
import ../../library/args/args
import ../../resource/cache/cache
import ../../resource/web/webopts
import ../../registry/subject/[subjects, views]
import ./frames

{.push raises: [].}

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    asked*: Asked ## the subject and frames
    things*: Option[seq[int64]]
      ## for the page: the things of the selection that are ticked (`?things=12.15`); none: all of it

  Raw = object ## what the options fill in
    help: bool
    asked: AskedArgs
    things: Option[seq[int64]]
    web: WebArgs

const thingsSep = '.'
  ## between the numbers of `--things`: an address writes it as it is (a comma would be three characters)

func thingsOf(value: string): Option[seq[int64]] =
  ## The numbers of things in a page's address (`12.15`), or none if it is not that.
  if not isOptionValue(value):
    return
  var ids: seq[int64]
  for word in value.split(thingsSep):
    if word.len notin 1 .. 18 or not word.allCharsInSet(Digits):
      return
    try:
      ids.add parseBiggestInt(word)
    except ValueError:
      return
  some(ids)

func isThings(value: string): bool =
  thingsOf(value).isSome

func mapSpec*(): Spec[Raw] =
  ## The options of `nch map`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes: webModes(
      "[SUBJECT]",
      file = "[--frames FRAME...]",
      worker = "[--frame FRAME [--things N.N...]]",
    ),
    opts:
      frameOptions(Raw, mapFramePoint) &
      @[
        custom(
          Raw,
          ["--things"],
          "N.N...",
          ~"for the page, with `--frame`: make it of these things only, those ticked of the selection",
          valid = check(isThings, "the numbers of things, like 12.15"),
          body = (p.things = thingsOf(value); fine),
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
  parsedOk(Params(web: web.params, asked: askedOf(raw.asked), things: raw.things))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, mapSpec(), Raw(web: WebArgs()), finish)
