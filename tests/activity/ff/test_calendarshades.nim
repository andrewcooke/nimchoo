## The shades of the models and of the activities on a calendar, on a ride with heart rate.

import std/[sequtils, strutils, unittest]
import nimchoo/core/[access, extension, line]
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/upkeep
import nimchoo/pkg/view/calendar/frames
from nimchoo/registry import allFragments, extensions, newAllAccess
import ../../support/[declared, env, rideworld, testglobals]

proc prepared(sh: CalendarShade, s: Session): seq[Line] =
  ## What the calendar does first: the work of the tables the shade reads.
  upkept(testGlobals(s.path), s, "test", sh.tables)

suite "calendar shades":
  teardown:
    useTestCache()
  test "a curve gives its value at the end of each interval; the impulse, the sum over each":
    let w = world("shades")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    let shades = extensions.get(calendarShadePoint)
    check shades.mapIt(it.name) == @["fitness", "fatigue", "form", "impulse"]
    # the ride is on 27 August 2018, 10:04 to 11:03 (-03:00): before it, after it, and the day it was in
    let ivs: seq[Interval] =
      @[(1535300000'i64, 1535370000'i64), (1535370000'i64, 1535400000'i64)]
    for sh in shades:
      discard prepared(sh, s)
      startRecording()
      let got = sh.make(s, ivs)
      let read = stopRecording()
      check got.values.len == 2 and got.label.len > 0
      check undeclared(read, sh.tables).len == 0
      if sh.name in ["fitness", "fatigue", "impulse"]:
        check got.values[0] == 0 and got.values[1] > 0

suite "the shades and frames of one model: what they need":
  teardown:
    useTestCache()
  test "with no FTHR, a warning that the impulses wait; with no model selected, a warning, the same for each":
    let w = world("needs", fthr = false)
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    defer:
      s.close()
    let ivs: seq[Interval] = @[(1535300000'i64, 1535400000'i64)]
    for sh in extensions.get(calendarShadePoint):
      check prepared(sh, s).mapIt(it.plainText).anyIt("wait for an FTHR" in it)
    s.db.execute("delete from model_selection")
    for sh in extensions.get(calendarShadePoint):
      check prepared(sh, s).len == 0
      let got = sh.make(s, ivs)
      check got.values.len == 0
      check got.warnings.mapIt(it.plainText) ==
        @[
          "no model is selected, so there is no " & sh.name &
            " to show (see `nch ff --select`)"
        ]
  test "each shows impulses, so each works them out first: its `make` only reads":
    for sh in extensions.get(calendarShadePoint):
      check "impulses" in tasksReading(testGlobals("x.db"), sh.tables)
