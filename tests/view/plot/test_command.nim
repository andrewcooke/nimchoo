## `nch plot` with the real frames (the models' and the activities'), on a ride with heart rate.

import std/[options, os, strutils, times, unittest]
import nimchoo/core/[access, extension, globals]
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/db/[access, store]
import nimchoo/pkg/resource/web/request
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/view/plot/[frames, params]
import nimchoo/pkg/view/plot/command as plotCommand
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[declared, env, rideworld, testglobals]

proc run(db: string, args: varargs[string]): int =
  plotCommand.run(testGlobals(db), @args)

proc rows(path: string): seq[string] =
  readFile(path).strip.splitLines

suite "nch plot":
  teardown:
    useTestCache() # (each world points NCH_CACHE at its own)
  test "ff: a CSV for each frame, a series for each selected model, the jump of the ride drawn where it is":
    let w = world("plot-ff")
    check run(w.db, "ff", "--days", "..2018-08-31", "--file") == exitOk
    for frame in ["fitness", "fatigue", "form"]:
      check fileExists(w.cache / "plot-ff-" & frame & "-to-2018-08-31.csv")
      check isCacheFileName("plot-ff-" & frame & "-to-2018-08-31.csv")
    let fitness = rows(w.cache / "plot-ff-fitness-to-2018-08-31.csv")
    check fitness[0] == "time,series,value"
    check fitness.len == 1 + 2 + 5
      # (before and at the ride, then the ends of five days: the 27th to the 31st)
    check fitness[1].endsWith("\"default\",0.0000")
    check not fitness[2].endsWith(",0.0000")
    let fatigue = rows(w.cache / "plot-ff-fatigue-to-2018-08-31.csv")
    let form = rows(w.cache / "plot-ff-form-to-2018-08-31.csv")
    # form is scaled fitness minus scaled fatigue (the default model: 1 and 5)
    let (fit, fat, frm) = (
      fitness[^1].split(',')[2].parseFloat,
      fatigue[^1].split(',')[2].parseFloat,
      form[^1].split(',')[2].parseFloat,
    )
    check abs(frm - (fit - fat)) < 1e-3
  test "the activities: the impulse of each day, a bar a day":
    let w = world("plot-activities")
    check run(w.db, "--file") == exitOk # (the subject when none is given)
    let impulse = rows(w.cache / "plot-activities-impulse.csv")
    check impulse.len == 2 and impulse[1].startsWith("2018-08-27T00:00:00")
    check abs(impulse[1].split(',')[2].parseFloat - 63.79) < 0.1
  test "the page lists every frame; the worker makes one frame for it; with no FTHR the impulses wait (a warning, not a failure)":
    let w = world("plot-page")
    check run(w.db, "ff", "--worker") == exitOk
    let page = readFile(w.cache / "plot-ff.html")
    check "\"name\":\"fitness\"" in page and "\"name\":\"form\"" in page and
      "plot.umd.min.js" in page
    check "function controls(" in page and ".controls {" in page and "{{" notin page
      # (the panel the frames are ticked in, and its look; the template all filled in)
    check run(w.db, "ff", "--worker", "--frame", "form") == exitOk
    check fileExists(w.cache / "plot-ff-form.csv")
    check run(w.db, "ff", "--worker", "--frame", "nope") == exitUsage
    check run(w.db, "nope", "--file") == exitUsage
    let v = world("plot-nofthr", fthr = false)
    check run(v.db, "ff", "--file") == exitOk
  test "an address with the period and a frame is one the server accepts, and the worker parses it the same":
    let r = route(
      parseTarget("/plot/ff?days=2018-08-01..2018-08-31&frame=form").get,
      @[pageOf("plot", plotSpec(), isWord)],
    )
    check r.isSome and
      r.get.args == @["ff", "--days", "2018-08-01..2018-08-31", "--frame", "form"]
    check webQuery(parseArgs(r.get.args & @["--worker"]).params) ==
      "days=2018-08-01..2018-08-31"
  test "each frame reads only the tables it declares":
    let w = world("plot-tables")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    let period = periodOf(parseArgs(@[]).params, 1600000000, utc())
    for f in extensions.get(plotFramePoint):
      discard upkept(testGlobals(w.db), s, "test", f.tables)
      startRecording()
      s.reading: # (as the view makes it: a frame writes nothing)
        discard f.make(s, period)
      let read = stopRecording()
      check read.len > 0
      checkpoint f.name & " reads " & $undeclared(read, f.tables)
      check undeclared(read, f.tables).len == 0

  test "each frame is named by a word":
    for f in extensions.get(plotFramePoint):
      check isWord(f.name)
