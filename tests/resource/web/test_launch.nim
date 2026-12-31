## What the server's workers are told: the same options as the command that started it.

import std/[os, unittest]
import nimchoo/core/[globals, theme]
import nimchoo/pkg/resource/web/launch
import ../../support/testglobals

suite "web: the options of the workers":
  test "they look at the same database, wherever they run, as the same user and offline if this is":
    check workerOptions(testGlobals("x.db", user = "bob")) ==
      @["--db", getCurrentDir() / "x.db", "--user", "bob", "--no-network"]

  test "a theme is passed on if the command line chose it":
    var g = testGlobals("/x.db")
    g.theme = Theme(name: "light", origin: "$NCH_THEME")
    check workerOptions(g) == @["--db", "/x.db", "--no-network"]
    g.theme.origin = themeOption
    check workerOptions(g) == @["--db", "/x.db", "--no-network", "--theme", "light"]
