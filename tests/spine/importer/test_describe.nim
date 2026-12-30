import std/[options, times, unittest]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/spine/importer/describe

let zone = utc()

func ride(
    place = some("Providencia"), name = some("Lo Barnechea and back"), path = "/x/a.fit"
): ActivityInfo =
  ActivityInfo(
    startT: UnixTime(1597384860),
    endT: UnixTime(1597384860 + 6120),
    sport: "cycling",
    subSport: "road",
    place: place,
    name: name,
    path: path,
  )

suite "importer: saying an activity":
  test "the line: start and end, the sport, then the place and the name":
    check activityShort(ride(), zone) ==
      "2020-08-14 06:01 Providencia / Lo Barnechea and back"
    check activityShort(ride(none(string), none(string)), zone) == "2020-08-14 06:01"
    check activityLine(ride(), zone) ==
      "2020-08-14 06:01-07:43 (cycling) Providencia / Lo Barnechea and back"
  test "an end on a later day has the days after it, counted by the dates in the zone":
    var a = ride()
    a.startT = UnixTime(1597447800) # 2020-08-14 23:30 UTC
    a.endT = UnixTime(1597448400) # 2020-08-14 23:40
    check activityLine(a, zone)[0 .. 22] == "2020-08-14 23:30-23:40 "
    a.endT = UnixTime(1597450200) # 2020-08-15 00:10: twenty minutes, a day later
    check activityLine(a, zone)[0 .. 23] == "2020-08-14 23:30-00:10+1"
    a.endT = UnixTime(1597450200 + 2 * 86400)
    check activityLine(a, zone)[0 .. 23] == "2020-08-14 23:30-00:10+3"
  test "the cells, to be lined up (a listing puts its figures after the sport)":
    check activityCells(ride(), zone, false) ==
      @["2020-08-14 06:01", "cycling", "Providencia / Lo Barnechea and back"]
    check activityCells(ride(), zone, true)[1] == "cycling/road" and
      activityCells(ride(), zone, true).len == 4
  test "place and name, whichever there are; nothing to say leaves the line short":
    check whereText(some("Providencia"), none(string)) == "Providencia"
    check whereText(none(string), some("around Recoleta")) == "around Recoleta"
    check whereText(none(string), none(string)) == ""
    check activityLine(ride(none(string), none(string)), zone) ==
      "2020-08-14 06:01-07:43 (cycling)"
  test "no GPS is said where the place and name would be, only if there is nothing else":
    check whereText(none(string), none(string), noPositions = true) == noGps
    check whereText(some("Providencia"), none(string), noPositions = true) ==
      "Providencia"
  test "the sport: the sub-sport only if verbose and it says something":
    check sportText("cycling", "road", false) == "cycling"
    check sportText("cycling", "road", true) == "cycling/road"
    check sportText("cycling", "generic", true) == "cycling"
    check sportText("", "", true) == "-"
  test "no sport recorded: nothing said of it in the line":
    let a = ActivityInfo(startT: UnixTime(1597384860), endT: UnixTime(1597384860))
    check activityLine(a, zone) == "2020-08-14 06:01-06:01"
  test "the zone moves the time":
    let plus2 = newTimezone(
      "+2",
      proc(t: Time): ZonedTime =
        ZonedTime(time: t, utcOffset: -7200, isDst: false),
      proc(t: Time): ZonedTime =
        ZonedTime(
          time: t - initDuration(seconds = 7200), utcOffset: -7200, isDst: false
        ),
    )
    check dateTimeText(UnixTime(1597384860), plus2) == "2020-08-14 08:01"
