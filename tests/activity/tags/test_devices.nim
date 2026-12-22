import std/[options, os, sequtils, times, unittest]
import nimchoo/core/[globals, ids, line]
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/step
import nimchoo/pkg/activity/tags/[devices, tag]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[shims, styles]

let dir = getTempDir() / "nch-test-tags-devices"

const
  day = 86_400
  base = 1_700_000_000 # (2023-11-14)

proc fresh(name: string): Session =
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc ride(s: Session, start: int, tags: varargs[string]): ActivityId =
  ## An activity starting at `start` with these tags.
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
    userId = s.userId,
    name = $start,
  )
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select max(id), 0, :t, :t + 100, :t, :t + 100 from file",
    t = start,
  )
  result = s.db.scalar(ActivityId, "select max(id) from activity")
  discard s.db.addTags(result, tags.mapIt(parseTag(it).tag.get))

const bowman = ["unit:edge", "bike:bowman", "sport:cycling:road"]

proc kinds(s: Session, id: ActivityId): seq[string] =
  missingOf(s, id).mapIt(it.sensor)

suite "tags: a sensor that every ride before had":
  test "missing when each of at least two rides in the 30 days before had it":
    let s = fresh("each")
    defer:
      s.close()
    discard s.ride(base, @bowman & "sensor:bike_speed" & "sensor:heart_rate")
    discard s.ride(base + day, @bowman & "sensor:bike_speed")
    let id = s.ride(base + 2 * day, @bowman)
    let m = missingOf(s, id)
    check m.mapIt(it.sensor) == @["bike_speed"] # (heart rate: only one of them had it)
    check m[0].bike == "bike:bowman" and m[0].sport == "cycling"
    check missingLine(m[0]).text == "warning: no bike_speed sensor"
    check styleOf(missingLine(m[0])[0]) == "warn"
    # once missing, the rides after compare with that one too: said once
    check s.kinds(s.ride(base + 3 * day, @bowman)).len == 0

  test "not with only one ride before, nor one older than 30 days":
    let s = fresh("few")
    defer:
      s.close()
    discard s.ride(base, @bowman & "sensor:bike_speed")
    check s.kinds(s.ride(base + day, @bowman)).len == 0
    discard s.ride(base + 2 * day, @bowman & "sensor:bike_speed")
    discard s.ride(base + 3 * day, @bowman & "sensor:bike_speed")
    check s.kinds(s.ride(base + 34 * day, @bowman)).len == 0
      # (the last two are 31 and 32 days before)

  test "only rides of the same bike (or none) and sport, that say what recorded them, are compared":
    let s = fresh("group")
    defer:
      s.close()
    for k in 0 .. 1:
      discard s.ride(
        base + k * day,
        ["unit:edge", "bike:cotic", "sport:cycling", "sensor:bike_speed"],
      )
      discard
        s.ride(base + k * day + 10, ["unit:edge", "sport:cycling", "sensor:power"])
      discard s.ride(
        base + k * day + 20,
        ["unit:edge", "bike:bowman", "sport:running", "sensor:cadence"],
      )
    check s.kinds(s.ride(base + 2 * day, @bowman)).len == 0
    check s.kinds(
      s.ride(base + 3 * day, ["unit:edge", "BIKE:Cotic", "sport:cycling:mtb"])
    ) ==
      @["bike_speed"]
        # (the bike as tags match, whatever the case; the sport's first part)
    check s.kinds(s.ride(base + 4 * day, ["unit:edge", "sport:cycling"])) == @["power"]
    check s.kinds(s.ride(base + 5 * day, ["bike:cotic", "sport:cycling"])).len == 0
      # (no unit: the file says nothing of its sensors)

suite "tags: what an import says of missing sensors":
  proc said(s: Session, ids: varargs[ActivityId]): seq[string] =
    ## The warnings after an import of these rides.
    for r in missingAfterImport.run(s, @ids, quietContext(Globals(offline: true))):
      check r.kind == rkWarning
      result.add r.line.text

  test "a sensor still missing from the latest ride, with the day it stopped":
    let s = fresh("still")
    defer:
      s.close()
    discard s.ride(base, @bowman & "sensor:bike_speed")
    discard s.ride(base + day, @bowman & "sensor:bike_speed")
    let stopped = s.ride(base + 2 * day, @bowman)
    let later = s.ride(base + 3 * day, @bowman)
    let since = base + 2 * day
    let on = since.fromUnix.local.format("yyyy-MM-dd")
    let warning = "no bike_speed sensor on the cycling rides on bike:bowman since " & on
    check s.said(stopped, later) == @[warning]
    check s.said(later) ==
      @[warning] # (said while it is missing: the latest ride lacks it)
    check s.said(s.ride(base + 30 * day, @bowman)) ==
      @[warning] # (last seen 29 days before)

  test "not once it is back, nor when missing for longer than 30 days":
    let s = fresh("back")
    defer:
      s.close()
    discard s.ride(base, @bowman & "sensor:bike_speed")
    discard s.ride(base + day, @bowman & "sensor:bike_speed")
    let stopped = s.ride(base + 2 * day, @bowman)
    let back = s.ride(base + 3 * day, @bowman & "sensor:bike_speed")
    check s.said(stopped, back).len == 0
    let s2 = fresh("gone")
    defer:
      s2.close()
    discard s2.ride(base, @bowman & "sensor:bike_speed")
    discard s2.ride(base + day, @bowman & "sensor:bike_speed")
    discard s2.ride(base + 2 * day, @bowman)
    check s2.said(s2.ride(base + 32 * day, @bowman)).len == 0
      # (last seen 31 days before)

  test "the latest ride of each group with a new ride, and not one used only now and then":
    let s = fresh("groups")
    defer:
      s.close()
    let cotic = ["unit:edge", "bike:cotic", "sport:cycling"]
    discard s.ride(base, @cotic & "sensor:heart_rate")
    discard s.ride(base + day, @cotic & "sensor:heart_rate")
    let old = s.ride(base + 2 * day, cotic)
    discard s.ride(base + 10, @bowman & "sensor:power")
    let once = s.ride(base + day + 10, @bowman)
    check s.said(once).len == 0 # (only one ride had it)
    check s.said(old, once) ==
      @[
        "no heart_rate sensor on the cycling rides on bike:cotic since " &
          (base + 2 * day).fromUnix.local.format("yyyy-MM-dd")
      ]
