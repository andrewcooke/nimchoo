## The local web server: runs `nch` commands named in addresses and shows their pages.
##
## A lightweight server on `127.0.0.1` that interprets the address as a command (`/map`, `/map?data=path`) and
## shows its page: the pages and their
## data are made in the cache directory's `user/` part (by default `~/.cache/nch/user/`; `nch --config` says where the
## cache is).  Any web page open in the browser can send requests to localhost, so the rules are strict (`request.nim`,
## pure, fuzzed): a GET with our own Host header (against DNS rebinding) and the token, in a cookie or once in the
## address; only the commands that packages offer (`web/pages`: the command, its options, a check for each
## value, made from the options of its worker's mode) with only their options, each once, together as the command's
## modes allow; values of the kind a cache file name can hold.  The command runs as `nch COMMAND --worker ARGS` in a
## child process, which makes the files again from the data as they are (a view is live: nothing is pinned in an
## address) and says which the page is.
## Every page is served by one server, in the background (`launch.nim`): the first view (`nch map`) starts
## it, and a later one finds it (`/status`, which answers only to the token in an `X-Nch-Token` header, never to a
## page's cookie); each opens its page there and returns.  `--start` makes sure of the server
## without opening the browser, `--stop` stops it from anywhere (`/stop`).  The libraries the pages load from a CDN,
## with their integrity hashes, are in `libraries.cdn` (built in, beside this file, and kept in the cache's `system/`
## part, where it can be edited).  The extension point `web/pages` is defined here; `map` contributes (what a
## view does with the web options is in `view.nim`).
##
## **What the pages share** is in `parts.nim`: the scripts of the panels of boxes to tick (`controls.js`), of the keys
## and their box (`keys.js`), of following what changes in the database (`changes.js`) and of the numbers of an axis
## (`axes.js`), which go before a page's own; the look of the panels (`panels.css`); and the theme's colours.

import ../../../core/manifest
import ./request

const package* = Package(
  depends: @[
    "args", "atomic", "cache", "child", "childasync", "db", "templating", "ui", "user",
    "version",
  ],
  fragments: @[],
  defines: @[
    pointDecl(
      webPagePoint,
      ptkVariant,
      summary =
        "the commands the server may run for a page, and the options they may be given (`map`)",
    )
  ],
)
