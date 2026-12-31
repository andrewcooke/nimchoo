## Runs the page of the map in a real Firefox (`nimble pages`): what is done on it, scene by scene, with the small world
## of the tests (`tools/pages/scenes.js`); or `nimble pages times`, how long it takes with every ride of the database
## (`tools/pages/times.js`, on a copy, which is deleted).  Before a review, and when a page has changed: the tests run
## the scripts in node with a stand-in for the browser, which has no layout and draws nothing.
##
## It needs `firefox` and `node`, and the network the first time (Leaflet, kept in `build/pages/libraries`).  All is in
## `build/pages`: a server of its own on any free port, its cache, and the pictures of the scenes that failed.

import std/[os, osproc, strutils]
import nimchoo/pkg/resource/db/store
import ../tests/support/webworld

const
  repository = currentSourcePath().parentDir.parentDir
  program = repository / "build" / "nch-test"
  folder = repository / "build" / "pages"

proc nch(args: openArray[string]): string =
  ## What `nch` prints, on the database of the pages; it ends this program if it fails.
  let (said, code) = execCmdEx(
    quoteShellCommand(@[program, "--no-network", "--db", folder / "nch.db"] & @args)
  )
  if code != 0:
    quit "nch " & args.join(" ") & " failed:\n" & said
  said

proc clear() =
  ## All but the libraries.
  createDir folder
  for kind, path in walkDir(folder):
    if kind == pcDir and path.extractFilename != "libraries":
      removeDir path
    elif kind == pcFile:
      removeFile path

proc run(script: string): int =
  ## The page of what is selected in `folder/nch.db`, served to a script.
  putEnv("NCH_CACHE", folder / "cache")
  putEnv("XDG_STATE_HOME", folder / "state")
  putEnv("NCH", program)
  putEnv("DB", folder / "nch.db")
  let said = nch(["map", "--start", "--port", "0"])
  let at = said.find("http://localhost:")
  if at < 0:
    quit "no address: " & said
  let url = said[at .. ^1].splitWhitespace[0]
  let port = url["http://localhost:".len .. ^1].split({'/', '?'})[0]
  defer:
    discard nch(["map", "--stop", "--port", port])
  let node = startProcess(
    "node",
    args = [repository / "tools" / "pages" / script, url, folder, folder / "libraries"],
    options = {poUsePath, poParentStreams},
  )
  result = node.waitForExit
  node.close

proc main(): int =
  for needed in ["firefox", "node"]:
    if findExe(needed).len == 0:
      quit needed & " is missing"
  let times = paramCount() == 1 and paramStr(1) == "times"
  if paramCount() > 0 and not times:
    quit "usage: nimble pages [times]"
  clear()
  if times:
    defer:
      removeFile folder / "nch.db"
    let (said, code) = execCmdEx(
      quoteShellCommand(
        ["sqlite3", "-readonly", defaultDbPath(), ".backup " & folder / "nch.db"]
      )
    )
    if code != 0:
      quit "could not copy the database: " & said
    discard nch(["activities", "--all", "--select"])
    return run("times.js")
  webWorld(folder / "nch.db")
  run("scenes.js")

quit main()
