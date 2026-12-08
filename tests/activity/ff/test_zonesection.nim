## The heart-rate zones of a ride as a section of the summary (ff/zonesection.nim).

import std/[sequtils, strutils, unittest]
import nimchoo/core/[extension, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/ff/zonesection
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, rideworld]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "zones")[0]

suite "ff: the heart-rate zones of a ride in the summary":
  teardown:
    useTestCache()
  test "the headline, then a line a zone, each as wide as the constants say; and a compact form":
    let w = world("zone-section")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(
      int64, "select min(activity_id) from series where reading = 'heart_rate'"
    )
    let forms = section.read(s, extensions, ride)
    check forms.len == 2
    let lines = forms[0].mapIt(it.plainText)
    check lines[0].startsWith("zones ") and "with heart rate, average " in lines[0] and
      "bpm, highest " in lines[0]
    let bars = lines[1 .. ^1].filterIt(it.startsWith("Z"))
    check bars.len in 5 .. 6 and bars[0].startsWith("Z1 ")
    for b in bars:
      check b.endsWith("bpm") and "% " in b
      check b.count("█") <= barWidth
    check bars.anyIt(it.count("█") == barWidth) # (the longest is the full width)
    check forms[1].len >= 2 and forms[1][1].plainText.startsWith("Z1 ") and
      " · Z2 " in forms[1][1].plainText
  test "nothing for a ride with no heart rate, or a user with no FTHR":
    let w = world("zone-section-none")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(
      int64, "select min(activity_id) from series where reading = 'heart_rate'"
    )
    s.db.execute("update user_profile set fthr_bpm = null")
    check section.read(s, extensions, ride).len == 0
