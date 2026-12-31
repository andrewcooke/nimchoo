## The scripts of the page of the map, run by node: the page as the program makes it, with its data, from a small world
## (`page.test.js`), and what it works out of the paths (`places.test.js`) and of
## the values (`lines.test.js`).

import std/[os, osproc, strutils, unittest]
import nimchoo/core/[globals, theme]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/view/map/command
import ../../support/[env, testglobals, webworld]

const here = currentSourcePath.parentDir

suite "map page: its scripts":
  test "the tests in JavaScript pass":
    let node = findExe("node")
    checkpoint "node is missing: it runs the tests of the web page (see README.md)"
    require node.len > 0
    let dir = getTempDir() / "nch-test-script"
    removeDir(dir)
    createDir(dir)
    putEnv("NCH_CACHE", dir / "cache")
    defer:
      useTestCache()
    webWorld(dir / "x.db")
    var g = testGlobals(dir / "x.db")
    g.theme = parseTheme(builtInThemes[0].text) # (without one, all is of one colour)
    for data in ["", "path", "places", "heartrate", "elapsed", "selection"]:
      let args = @["--worker"] & (if data.len > 0: @["--data", data]
      else: @[])
      require command.run(g, args) == exitOk
    putEnv("DATA", dir / "cache" / "user")
    defer:
      delEnv("DATA")
    let (said, code) = execCmdEx(
      quoteShellCommand(
        [
          node,
          "--test",
          "--test-timeout=30000",
          here / "page.test.js",
          here / "places.test.js",
          here / "lines.test.js",
          here / "state.test.js",
        ]
      )
    )
    for line in said.splitLines:
      checkpoint line
    check code == 0
