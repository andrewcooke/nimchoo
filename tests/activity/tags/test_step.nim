import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/ride/recording
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/spine/importer/[importer, steps]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/tags/[step, tag]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/[choochoo, shims]

const
  profilePath = sdkProfile
  ride = testSource / "personal/2018-08-27-rec.fit"

let p = loadProfile(profilePath)
let dir = getTempDir() / "nch-test-tags-step"

suite "tags: what recorded an activity, as tags":
  test "the unit and each kind of sensor":
    check deviceTags(
      Devices(unit: some("edge_130_plus"), sensors: @["bike_speed", "heart_rate"])
    )
      .mapIt($it) == @["unit:edge_130_plus", "sensor:bike_speed", "sensor:heart_rate"]
    check deviceTags(Devices()).len == 0
    check deviceTags(Devices(unit: some("a b"))).len == 0 # (cannot be a tag)

  test "an import gives them from the file":
    removeDir(dir / "devices")
    createDir(dir / "devices")
    let s = openSession(
      dir / "devices" / "x.db",
      allFragments,
      access = allAccess,
      extensions = extensions,
    )
    defer:
      s.close()
    var ws: seq[Warning]
    discard s.importFile(
      p,
      "ride.fit",
      readBytes(testSource / "personal/2016-07-19-mpu-s-z2.fit"),
      ws,
      @[tagsStep],
      @[],
    )
    let tags =
      s.tagsOf(ActivityId(s.db.scalar(int64, "select id from activity"))).mapIt($it)
    for t in [
      "unit:fr230", "sensor:bike_cadence", "sensor:bike_speed", "sensor:heart_rate"
    ]:
      check t in tags

suite "tags: the sport as a tag":
  test "sport:SPORT:SUB-SPORT, or sport:SPORT when there is no sub-sport; no sport, no tag":
    check $sportTag(some("cycling"), some("road")).get == "sport:cycling:road"
    check $sportTag(some("cycling"), none(string)).get == "sport:cycling"
    check $sportTag(some("open_water"), none(string)).get == "sport:open_water"
    check sportTag(none(string), some("road")).isNone

  test "what a template of the path caught is a tag: key:value, or the value; what cannot be one is said":
    check $labelTag(PathLabel(key: some("bike"), value: "Cotic")).tag.get == "bike:Cotic"
    check $labelTag(PathLabel(key: none(string), value: "commute")).tag.get == "commute"
    let bad = labelTag(PathLabel(key: some("bike"), value: "my bike"))
    check bad.tag.isNone and bad.problem.get.contains("' '")

  test "an import with labels gives their tags too, and warns of one that cannot be a tag":
    removeDir(dir / "labels")
    createDir(dir / "labels")
    let s = openSession(
      dir / "labels" / "x.db", allFragments, access = allAccess, extensions = extensions
    )
    defer:
      s.close()
    var ws: seq[Warning]
    let labels = @[
      PathLabel(key: some("bike"), value: "cotic"),
      PathLabel(key: none(string), value: "a b"),
    ]
    let r = s.importFile(p, "ride.fit", readBytes(ride), ws, @[tagsStep], labels)
    check r.activities == 1
    let a = ActivityId(s.db.scalar(int64, "select id from activity"))
    check "bike:cotic" in s.tagsOf(a).mapIt($it)
    check r.warnings.anyIt(it.kind == wkPathTag)

  test "an import gives a ride its sport as a tag":
    removeDir(dir)
    createDir(dir)
    let s = openSession(
      dir / "x.db", allFragments, access = allAccess, extensions = extensions
    )
    defer:
      s.close()
    var ws: seq[Warning]
    let r = s.importFile(p, "ride.fit", readBytes(ride), ws, @[tagsStep])
    check r.activities == 1
    check r.extras[0].n == 2 # (and its unit, which the profile does not name)
    let a = ActivityId(s.db.scalar(int64, "select id from activity"))
    check s.tagsOf(a).mapIt($it) ==
      @["sport:cycling", "unit:garmin-2503"]
        # (cycling, generic: the file's; a unit with no sensors)
