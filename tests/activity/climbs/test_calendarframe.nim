## The frame of the climbs on a calendar (climbs/calendarframe.nim): the days you went up a selected climb.

import std/[os, unittest]
import nimchoo/core/extension
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/view/calendar/frames
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/mapworld

let dir = getTempDir() / "nch-test-climbs-calendar"

proc climbsFrame(): CalendarFrame =
  for f in extensions.get(calendarFramePoint):
    if f.subject == "climbs":
      return f
  raiseAssert "no calendar frame of the climbs"

suite "climbs on the calendar":
  test "a day is marked for each attempt on a selected climb, and the line sums them up":
    let w = world(dir, "marks")
    withClimb(w.db) # (ridden once, by activity 1, at t = 1)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    check climbsFrame().make(s).marks.len == 0 # (nothing selected)
    s.db.execute(
      "insert into climb_selection(user_id, segment_id, n) select :userId, id, (select count(*) from climb_selection where user_id = :userId) + row_number() over (order by id) - 1 from segment",
      userId = s.userId,
    )
    let made = climbsFrame().make(s)
    check made.marks == @[UnixTime(1)]
    check made.summary.text == "done: 1 attempt on the 1 selected climb"
