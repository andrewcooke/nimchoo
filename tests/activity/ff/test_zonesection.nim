## The heart-rate zones of a ride as a section of the summary (ff/zonesection.nim).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[extension, line, tabular]
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/spine/user/[profile, session, zones]
import nimchoo/pkg/activity/ff/zonesection
import nimchoo/pkg/view/summary/[blocks, sections]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[env, pieces, rideworld]

let section = extensions.get(summarySectionPoint).filterIt(it.name == "zones")[0]

suite "ff: the heart-rate zones of a ride in the summary":
  teardown:
    useTestCache()
  test "the headline, then a table, a row a zone: its bar as long as the constants say, its time, share and range":
    let w = world("zone-section")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    let ride = s.db.scalar(
      int64, "select min(activity_id) from series where reading = 'heart_rate'"
    )
    let ps = section.read(s, extensions, ride)
    let lines = ps.linesIn
    check lines[0].plainText.startsWith("zones ") and ": average " in lines[0].plainText and
      "bpm, highest " in lines[0].plainText
    let piece = ps[1]
    check piece.kind == bkTable
    let table = piece.grid
    check table.headings.mapIt(it.text) == @["zone", "", "time", "share", "range"]
    let rows = table.rows.mapIt(it.cells)
    check rows.len in 5 .. 6 and rows[^1][0].text == "Z1" and
      rows[^1][4].text.startsWith("..") # (the hardest at the top)
    check rows.allIt(it[1].text.len <= barWidth and it[1].text.strip == "")
    check rows.anyIt(it[1].text.len == barWidth) # (the longest is the full width)
    for r in rows:
      # (shaded evenly from the first zone, at 0, to the last of six, at 1)
      if r[1].len > 0:
        let zone = parseInt(r[0].text[1 ..^ 1])
        check r[1][0].styles.mapIt($it) ==
          @["hrzone", formatFloat((zone - 1) / 5, ffDecimal, 2)]
    check piece.about.len == rows.len
    for k, r in rows:
      # (each row about its zone, in the colour of its bar's place on the scale; none if it was never there)
      let a = piece.about[k]
      check a.isSome == (r[2].text != "0s")
      if a.isSome:
        check "Z" & $a.get.band == r[0].text and $a.get.styles[0] == "inzone"
    check numberColumns(rows) == @[2, 3] # (the time and the share to the right)
  test "a row a zone, however many the user has":
    let w = world("zone-section-three")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
    s.writing:
      setZones(s, s.userId, parseZones("1,2").get)
        # (three zones, every reading in the last)
    let ride = s.db.scalar(
      int64, "select min(activity_id) from series where reading = 'heart_rate'"
    )
    let rows = section.read(s, extensions, ride)[1].grid.rows.mapIt(it.cells)
    check rows.mapIt(it[0].text) == @["Z3", "Z2", "Z1"]
    check rows[0][4].text.endsWith("bpm..") and rows[0][3].text == "100%"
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
