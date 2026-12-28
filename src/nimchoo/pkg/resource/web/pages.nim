## What the commands with web pages share for making their files: making the cache directories,
## and escaping text for a page (re-exported from pkg/library/templating).

import std/[os, strutils]
import ../../../core/globals
import ../../library/templating/templating
import ../cache/[cache, unpack]
export templating.htmlEscape

{.push raises: [].}

const
  warningsHeader* = "X-Nch-Warnings"
    ## what the worker said of the data it made (a frame's warnings, the lines after its path): a JSON array of texts,
    ## percent-encoded (a header is ASCII), read by `fetchFrameJs`
  fetchFrameJs* =
    """
  // a frame's data from the server (web/pages.nim): resolves to the response and what the frame said of its data (its
  // warnings); a failure is an error saying why, as the server said it (its page as text), not just its status
  function fetchFrame(url, name) {
    return fetch(url).then(async (r) => {
      if (!r.ok) {
        const why = new DOMParser().parseFromString(await r.text(), 'text/html').body.textContent.trim();
        throw new Error(name + ': ' + (why || 'HTTP ' + r.status));
      }
      const said = r.headers.get('""" &
    warningsHeader & """');
      return { response: r, warnings: said ? JSON.parse(decodeURIComponent(said)) : [] };
    });
  }
"""
    ## the script both pages fetch their frames with (`{{{fetch-frame}}}` in their templates)

const
  controlsJs* = staticRead("controls.js")
    ## the panel over a page that its frames and things are ticked in (`{{{controls}}}` in the script of a template)
  controlsCss* = staticRead("controls.css") ## its look (`{{{controls-css}}}`)

func scriptJson*(json: string): string =
  ## JSON text to put in a page's script: every `<` written `\u003c`, so nothing in it can end the script or open a
  ## comment (`</script`, `<!--`).  In JSON a `<` is only ever inside a string, where the escape means the same.
  json.replace("<", "\\u003c")

proc cannotWrite*(g: Globals, command, dir: string): int =
  ## A failure to write in the cache (or to make its directories), as the current exception says: the one message of
  ## every page command.
  failure(g, command, "cannot write to " & dir & ": " & getCurrentExceptionMsg())

proc templateFailure*(g: Globals, command, msg: string): int =
  ## A page that cannot be made from its template, said the one way (the templates and the libraries are the user's to
  ## edit).
  failure(
    g,
    command,
    "cannot make the page: " & msg &
      " (the templates are in system/templates/ and the libraries are system/libraries.cdn, in the cache directory; delete one to have the system standard again)",
  )

proc makeCacheDirs*(dir: string) {.raises: [IOError, OSError].} =
  ## The cache directory and its two parts, if they are not there (and the licence notice in `system/`).
  createDir userDir(dir)
  createDir systemDir(dir)
  unpackNotice(dir)
