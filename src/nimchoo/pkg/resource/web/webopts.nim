## The options every command with web pages takes (`--worker`, `--stop`, and `--port`, `--start` and `--new-token` for
## serving, which is what the command does when it is not told otherwise: one server for every page, see launch.nim):
## parsed and described in one place, with the modes they make (`webModes`: serve, the worker, `--stop`), so that the
## commands cannot differ.  Pure.

import std/options
import ../../library/args/args
import ./request

{.push raises: [].}

type
  WebArgs* = object
    ## The web options as they are read (a builder: `webParams` turns them into a `WebMode`, in the mode found).
    worker*: bool ## for programs: make the files, print the page's path, then the data's
    start*: bool ## serving, but do not open the browser
    stop*: bool ## `--stop`: stop the server
    newToken*: bool ## serving, with a new secret token (the old bookmarks stop working)
    port*: Option[int]
      ## `--port`: serving on this port (0: any free one); none: it was not given, which is not the default port

  WebKind* = enum
    wkServe ## the default: show the page in the browser, served on localhost
    wkWorker ## for programs: also make the page, and print the paths
    wkStop ## `--stop`: stop the server on the port

  WebMode* = object ## What the web options ask for.
    case kind*: WebKind
    of wkServe:
      start*: bool
      newToken*: bool
      port*: int
    of wkStop:
      stopPort*: int
    of wkWorker:
      discard

proc takePort(name, value: string, port: var Option[int]): Problem =
  ## The value of `--port`: a port number.
  var n = 0
  if not parseIntIn(value, 0, 65535, n):
    return valueIs(name, "a port number, 0 to 65535", value)
  port = some(n)
  fine

func portHelp(page: string): Line =
  ~"the port to serve {page} on (default {defaultPort}, the keypad digits of \"mchoo\"; 0: any free one)"

template webOptions*(P: typedesc, field: untyped, page: string): seq[Opt[P]] =
  ## The web options as options of a command whose `P` holds them in `field` (a `WebArgs`): `page` is what is shown
  ## ("the map").  Without `--worker` the command serves the page and opens it.
  @[
    customFlag(
      P,
      ["--worker"],
      ~"for programs: make the web page, or with `--data` data of it, and print its path, then what is said of the data (a warning to a line), and nothing else",
      body = (p.field.worker = true; fine),
    ),
    custom(
      P, ["--port"], "N", portHelp(page), body = takePort(name, value, p.field.port)
    ),
    customFlag(
      P,
      ["--start"],
      ~"start the server, if none is running, and print the address of the page without opening the browser",
      body = (p.field.start = true; fine),
    ),
    customFlag(
      P,
      ["--stop"],
      ~"stop the server (the one that serves the pages of every `nch` command, on the port)",
      body = (p.field.stop = true; fine),
    ),
    customFlag(
      P,
      ["--new-token"],
      ~"make a new secret (old bookmarks stop working; the secret is kept in the cache directory, readable only by you)",
      body = (p.field.newToken = true; fine),
    ),
  ]

func webModes*(view, worker: string): seq[Mode] =
  ## The modes of a view, one for each `WebKind`: `view` is the part every mode but `--stop` takes (what the
  ## page is of), `worker` what the worker takes
  ## besides (the options of the page's address: `[--data NAME]`).  A line a page's address makes fits the worker's
  ## mode, as `view` is the same.
  @[
    wkServe:
      mode(view & " [--start] [--port N] [--new-token]", ~"show it in the browser"),
    wkWorker: mode(view & " --worker " & worker, ~"for the server", hidden = true),
    wkStop: mode("--stop [--port N]", ~"stop the server"),
  ]

func webParams*(kind: WebKind, w: WebArgs): Parsed[WebMode] =
  ## What the web options ask for, in the mode found (the modes say what goes together); or what is wrong: `--stop` of
  ## port 0, which means any free port when serving and so names no server.
  case kind
  of wkStop:
    if w.port == some(0):
      return problemWith[WebMode](
        ~"`--stop` needs the port of a server: 0 means any free port, only when serving"
      )
    parsedOk(WebMode(kind: wkStop, stopPort: w.port.get(defaultPort)))
  of wkWorker:
    parsedOk(WebMode(kind: wkWorker))
  of wkServe:
    parsedOk(
      WebMode(
        kind: wkServe,
        start: w.start,
        newToken: w.newToken,
        port: w.port.get(defaultPort),
      )
    )
