## The command line of `nch map`, parsed.  Pure.  `--data` and `--things` are in the worker's mode, so they may be in
## the page's address (`/map?data=path&things=12.15`): the list of what a page may be given is made from the modes
## (`web/request.pageOf`).

import std/[options, sequtils, strutils]
import ../../library/args/args
import ../../resource/cache/cache
import ../../resource/web/webopts
import ../../registry/subject/subjects

{.push raises: [].}

type
  Params* = object
    web*: WebMode ## `--file`, `--worker` and the options of serving
    data*: Option[string]
      ## for the page: make this data of it, not the page (`?data=path`)
    things*: Option[seq[int64]]
      ## for the page: the activities the data are of (`?things=12.15`); none: all that are selected

  Raw = object ## what the options fill in
    help: bool
    data: Option[string]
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
    modes: webModes("", file = "", worker = "[--data NAME [--things N.N...]]"),
    opts:
      @[
        custom(
          Raw,
          ["--data"],
          "NAME",
          ~"for the page, with `--worker`: make what it asks for by this name (a value to plot, the routes, the climbs and segments)",
          valid = check(isWord, "the name of data of the page"),
          body = (p.data = some(value); fine),
        ),
        custom(
          Raw,
          ["--things"],
          "N.N...",
          ~"for the page, with `--data`: make it of these activities only, of those selected",
          valid = check(isThings, "the numbers of things, like 12.15"),
          body = (p.things = thingsOf(value); fine),
        ),
      ] & webOptions(Raw, web, "the map", "a GeoJSON file of the routes") &
      @[helpFlag(Raw)],
  )

func finish(mode: WebKind, raw: Raw): Parsed[Params] =
  let web = webParams(mode, raw.web)
  if web.kind != pkOk:
    return problemWith[Params](web.why)
  parsedOk(Params(web: web.params, data: raw.data, things: raw.things))

proc parseArgs*(args: seq[string]): Parsed[Params] =
  ## The command line, in one of the modes of a view (`webModes`).
  parseModes(args, mapSpec(), Raw(web: WebArgs()), finish)
