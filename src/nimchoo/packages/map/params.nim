## The command line of `nch map`, parsed.  Pure.  `nch map [SUBJECT]`: the subject is what the map is of (the view's default, `defaultSubject` of its command, if it
## is left out); `--frames` says which frames `--file` makes, and `--frame` which one the worker makes for the page; which names
## exist is the registry's to say (`subject/subjects`, `map/frames`), so the command checks them, not the parser.  `--frame` is
## in the worker's mode, so it may be in the page's address (`/map/activities?frame=heat`): the list of what a page may be
## given is made from the modes (`web/request.pageOf`).

import std/[options, strutils]
import ../../core/[extension, globals]
import ../util/args/args
import ../subject/[subjects, views]
import ../../core/errors
import ../web/webopts
import ./frames

{.push raises: [].}

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    subject*: Option[string] ## none: the default subject
    frames*: seq[string]
      ## what to draw, in the order given; none: the frames that are shown unless told otherwise
    frame*: Option[string]
      ## for the page (with `--worker`): make the data of this one frame, not the page (`?frame=heat`)

  Raw = object ## what the options fill in
    help: bool
    subjects: seq[string]
    frames: seq[string]
    frame: string
    web: WebArgs

func completeFrames(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
  ## The names of the frames that start with what is typed (of every subject: the words before it are not known here).
  for f in g.extensions.get(mapFramePoint):
    if f.name.startsWith(typed) and f.name notin result:
      result.add f.name

proc takeFrames(p: var Raw, name: string, values: seq[string]): Problem {.nimcall.} =
  if values.len == 0:
    return refuse(~"`{name}` needs at least one frame")
  for v in values:
    if not isWord(v):
      return refuse(~"'{v}' is not a name of a frame")
  p.frames.add values
  fine

proc completeSubjects(
    g: Globals, typed: string
): seq[string] {.nimcall, raises: [StoreError].} =
  ## The subjects that have frames for a map: what the shell may offer for SUBJECT.
  subjectsWith(g, mapFramePoint, typed)

func mapSpec*(): Spec[Raw] =
  ## The options of `nch map`, with the web options, and its modes (those of every view).
  Spec[Raw](
    modes:
      webModes("[SUBJECT]", file = "[--frames FRAME...]", worker = "[--frame FRAME]"),
    opts:
      @[
        listOption[Raw](
          ["--frames"],
          takeFrames,
          "FRAME...",
          ~"with `--file`: the frames to make a file of, separated by spaces (see the table below); default: those marked *.  On the page, tick the frames to draw",
          completion = completesFrom(completeFrames),
          valid = isWord,
        ),
        text(
          Raw,
          ["--frame"],
          frame,
          "FRAME",
          ~"for the page, with `--worker`: make the data of this one frame (the page fetches each frame it shows)",
          valid = isWord,
        ),
      ] & webOptions(Raw, web, "the map", "a GeoJSON file for each frame") &
      @[helpFlag(Raw)],
    positionalDoc:
      PositionalDoc(name: "SUBJECT", completion: completesFrom(completeSubjects)),
    positional: proc(p: var Raw, arg: string): Problem {.nimcall, raises: [].} =
      takeSubject(p.subjects, arg),
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  parsedOk(
    Params(
      web: webParams(mode, raw.web),
      subject: (if raw.subjects.len == 1: some(raw.subjects[0])
      else: none(string)),
      frames: raw.frames,
      frame: (if raw.frame.len > 0: some(raw.frame) else: none(string)),
    )
  )

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, mapSpec(), Raw(web: WebArgs()), finish)
