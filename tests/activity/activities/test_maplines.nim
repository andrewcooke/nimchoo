## The values of a ride along its distance, for the plots of the map (activities/maplines.nim, altitude/plotframe.nim).

import std/[math, os, sequtils, strutils, unittest]
import nimchoo/core/[access, extension]
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[access, sqltext]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/activities/subject
import nimchoo/pkg/activity/sectors/kinds
import nimchoo/pkg/view/map/[command, lines]
from nimchoo/registry import allFragments, extensions, newAllAccess
import ../../support/[arrays, climbdata, declared, env, rideworld, testglobals]

proc lineOf(name: string): MapLine =
  for l in extensions.get(mapLinePoint):
    if l.subject == "activities" and l.name == name:
      return l
  raiseAssert "no such line: " & name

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
    check lineOf("distance").along(s, 1) == @[(1000'i64, 0.0), (1010'i64, 0.05)]
    check lineOf("speed").make(s, 1).mapIt(it.value) == @[18.0, 36.0]
    check lineOf("elapsed").make(s, 1) == @[(1000'i64, 0.0), (1010'i64, 10.0)]
    check lineOf("altitude").make(s, 1).len == eastbound(5.0).len
    for name in ["gradient100m", "gradient500m"]:
      check lineOf(name).make(s, 1).len > 0 and lineOf(name).make(s, 2).len == 0
    check lineOf("altitude").make(s, 2).len == 0 # (its terrain is not stored)
    check lineOf(pathName).path(s, 1).mapIt(it.len) == @[eastbound(5.0).len]
    check lineOf("heartrate").make(s, 1).len == 0 # (it has none)
    check lineOf("elapsed").make(s, 2).len == 0

  test "a ride is listed by its day, and by its time too if another listed is of that day":
    let s = fresh("map-picks")
    defer:
      s.close()
    const day = 86_400
    s.addRide("default", "a", 10 * day + 43_200, 5.0, eastbound(5.0))
    s.addRide("default", "b", 10 * day + 46_800, 5.0, eastbound(5.0))
    s.addRide("default", "c", 20 * day + 43_200, 5.0, eastbound(5.0))
    let picks = picksWhere(s, sqlOf("(1, 2, 3) order by a.id"))
    check picks.mapIt(it.short.len) == @["1970-01-11 12:00".len, 16, "1970-01-21".len]
    check picks.allIt(it.label.startsWith(it.short))

  test "on a real ride, each declares the tables it reads, and the page's address gives its file":
    let w = world("map-lines-real", ride = "2018-03-04-qdp.fit")
    let s = openSession(
      w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
    )
    for l in extensions.get(mapLinePoint):
      checkpoint l.name
      startRecording()
      case l.kind
      of lnValue:
        discard l.make(s, 1)
      of lnDistance:
        discard l.along(s, 1)
      of lnPath:
        discard l.path(s, 1)
      of lnStretches:
        discard l.stretches(s, @[1'i64])
      let read = stopRecording()
      check read.len > 0
      # (what is said of a sector is read by its kind, which declares it)
      let kinds = (
        if l.kind == lnStretches: s.extensions.get(sectorKindPoint).mapIt(it.tables)
        else: @[]
      )
      check undeclared(read, l.tables & kinds.concat).len == 0
    s.close()
    defer:
      useTestCache()
    let g = testGlobals(w.db)
    proc file(name: string): seq[string] =
      check command.run(g, @["activities", "--worker", "--frame", name]) == 0
      for path in walkDirRec(getEnv("NCH_CACHE")):
        if path.endsWith("map-activities-" & name & ".csv"):
          result = readFile(path).strip.splitLines

    let made = file("heartrate")
    check made.len == 2 # (the distances, and the ride)
    check made[0].startsWith("thing,0.00,0.01,") and made[1].startsWith("1,")
    check made[0].count(',') == made[1].count(',')
    let path = file(pathName)
    check path.len == 1 and path[0].startsWith("1,")
    check path[0].count(',') mod 3 == 0 # (its number, then threes)
    check command.run(g, @["activities", "--worker"]) == 0
    let page = readFile(getEnv("NCH_CACHE") / "user" / "map-activities.html")
    check page.contains("{\"name\":\"heartrate\"")
    check not page.contains("{\"name\":\"power\"") # (the ride has none)
