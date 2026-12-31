## The values of a ride along its distance, for the plots of the map (activities/maplines.nim, altitude/maplines.nim).

import std/[math, options, os, sequtils, strutils, unittest]
import nimchoo/core/[access, extension, ids]
import nimchoo/pkg/library/readings/[believed, readings]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[access, statement]
import nimchoo/pkg/spine/series/stored
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/sectors/kinds
import nimchoo/pkg/activity/tags/tag
import nimchoo/pkg/view/map/[command, lines]
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, climbdata, declared, env, rideworld, testglobals]

proc lineOf(name: string): MapValue =
  for l in extensions.get(mapValuePoint):
    if l.name == name:
      return l
  raiseAssert "no such line: " & name

let rides = extensions.get(mapRidesPoint)[0]

suite "activities: the lines of the map's plots":
  test "each is of its ride, in the unit it says; the time is from the start; the altitude is the ride's":
    let s = fresh("map-lines")
    defer:
      s.close()
    s.addRide("default", "a", 1000, 5.0, eastbound(5.0))
    s.addRide("default", "b", 50_000, 5.0, eastbound(5.0), withTerrain = false)
    let t0 = UnixTime(1000)
    s.db.putSeries(1, rdDistance, @[(t0, 0.0), (UnixTime(1010), 50.0)])
    s.db.putSeries(1, rdSpeed, @[(t0, 5.0), (UnixTime(1010), 10.0)])
    check rides.distance(s, 1) == @[(t0, 0.0), (UnixTime(1010), 50.0)]
    check lineOf("speed").make(s, 1).mapIt(it.v) == @[18.0, 36.0]
    check lineOf("elapsed").make(s, 1) == @[(t0, 0.0), (UnixTime(1010), 10.0)]
    check lineOf("altitude").make(s, 1).len in
      eastbound(5.0).len - 1 .. eastbound(5.0).len # (a position every 5 m, as its steps)
    for name in ["gradient100m", "gradient500m"]:
      check lineOf(name).make(s, 1).len > 0 and lineOf(name).make(s, 2).len == 0
    check lineOf("altitude").make(s, 2).len == 0 # (its terrain is not stored)
    check rides.path(s, 1).mapIt(it.len) == @[eastbound(5.0).len]
    check lineOf("heartrate").make(s, 1).len == 0 # (it has none)
    check lineOf("elapsed").make(s, 2).len == 0

  test "a reading is as believed (as the figures count it), not as recorded":
    let w = world("map-lines-believed", ride = "2018-03-04-qdp.fit")
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
      useTestCache()
    for (name, reading, factor) in [
      ("heartrate", rdHeartRate, 1.0), ("speed", rdSpeed, 3.6)
    ]:
      var recorded = readSeries(s.db, ActivityId(1), reading)
      recorded[recorded.len div 2][1] += 100.0 # (a spike: 100 bpm, 360 km/h)
      s.db.execute(
        "delete from series where activity_id = 1 and reading = :reading",
        reading = readingSpecs[reading].name,
      )
      s.db.putSeries(1, reading, recorded)
      let drawn = lineOf(name).make(s, 1)
      check drawn == believed(reading, recorded).mapIt((t: it.t, v: it.v * factor))
      check drawn.len < recorded.len

  test "a ride has a cadence and no steps; a run or a walk has steps, twice as many, and no cadence":
    let w = world("map-lines-steps", ride = "2018-03-04-qdp.fit") # (one with cadence)
    let s = openSession(w.db, allFragments, access = allAccess, extensions = extensions)
    defer:
      s.close()
      useTestCache()
    let rpm = lineOf("cadence").make(s, 1)
    check rpm.len > 0 and lineOf("steps").make(s, 1).len == 0
    discard s.db.addTags(ActivityId(1), [parseTag("sport:walking").tag.get])
    let steps = lineOf("steps").make(s, 1)
    check lineOf("cadence").make(s, 1).len == 0 and steps.len == rpm.len
    for i, (t, v) in steps:
      # (each reading as recorded, or halved where it was taken as doubled)
      check t == rpm[i].t and (v == rpm[i].v * 2 or v == rpm[i].v)

  test "on a real ride, each declares the tables it reads, and the page's address gives its file":
    let w = world("map-lines-real", ride = "2018-03-04-qdp.fit")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    proc declares(name: string, tables: seq[string], read: proc()) =
      checkpoint name
      startRecording()
      read()
      let used = stopRecording()
      check used.len > 0 and undeclared(used, tables).len == 0

    for v in extensions.get(mapValuePoint):
      declares(
        v.name,
        v.tables,
        proc() =
          discard v.make(s, 1),
      )
    declares(
      "rides",
      rides.tables,
      proc() =
        discard rides.distance(s, 1)
        discard rides.path(s, 1),
    )
    # (what is said of a sector is read by its kind, which declares it)
    let kinds = s.extensions.get(sectorKindPoint).mapIt(it.tables).concat
    for p in extensions.get(mapPlacesPoint):
      declares(
        "places",
        p.tables & kinds,
        proc() =
          discard p.places(s, @[1'i64]),
      )
    s.close()
    defer:
      useTestCache()
    let g = testGlobals(w.db)
    proc file(name: string): seq[string] =
      check command.run(g, @["--worker", "--data", name]) == 0
      for path in walkDirRec(getEnv("NCH_CACHE")):
        if path.endsWith("map-" & name & ".csv"):
          result = readFile(path).strip.splitLines

    let made = file("heartrate")
    check made.len == 2 # (the distances, and the ride)
    check made[0].startsWith("thing,0.00,0.01,") and made[1].startsWith("1,")
    check made[0].count(',') == made[1].count(',')
    let path = file(pathName)
    check path.len == 1 and path[0].startsWith("1,")
    check path[0].count(',') mod 3 == 0 # (its number, then threes)
    check command.run(g, @["--worker"]) == 0
    let page = readFile(getEnv("NCH_CACHE") / "user" / "map-page.html")
    check page.contains("{\"name\":\"heartrate\"")
    check not page.contains("{\"name\":\"power\"") # (the ride has none)
