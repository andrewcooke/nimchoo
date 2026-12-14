import std/[options, os, sequtils, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/fold/fold
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/tags/[sport, tag]
from nimchoo/registry import allAccess, allFragments, extensions
import ../../support/userdata

let dir = getTempDir() / "nch-test-tags-sport"

suite "tags: an activity's sport":
  test "the text of the tag as the sport and the sub-sport":
    check sportParts("cycling:road") == ("cycling", "road")
    check sportParts("cycling") == ("cycling", "")
    check sportParts("cycling:road:fast") == ("cycling", "road:fast")
    check sportParts("") == ("", "")

  test "the sport is the sport: tag, as given (and folded, to compare); the first of several; none, nothing; another tag is not one":
    removeDir(dir)
    createDir(dir)
    let s = openSession(
      dir / "x.db", allFragments, access = allAccess, extensions = extensions
    )
    defer:
      s.close()
    for name in ["none", "one", "two", "case", "other"]:
      fill(s, name)
    proc give(name: string, tags: varargs[string]) =
      let a = s.db.scalar(
        int64,
        "select a.id from activity a join file f on f.id = a.file_id where f.name = :name",
        name = name,
      )
      for t in tags:
        discard s.db.addTags(ActivityId(a), [parseTag(t).tag.get])

    give("one", "sport:cycling:road", "bike:cotic")
    give("two", "sport:running", "sport:cycling")
    give("case", "Sport:Cycling:Gravel")
    give("other", "sportive", "sport")
    var got: seq[(string, string)]
    for r in s.db.query(
      (string, string),
      "select f.name, " & sportSql() &
        " from activity a join file f on f.id = a.file_id order by a.id",
    ):
      got.add r
    check got ==
      @[
        ("none", ""),
        ("one", "cycling:road"),
        ("two", "cycling"), # (the first in the order of their folded forms)
        ("case", "Cycling:Gravel"),
        ("other", ""),
      ]
    var top: seq[(string, string)]
    for r in s.db.query(
      (string, string),
      "select f.name, " & topSportSql() &
        " from activity a join file f on f.id = a.file_id order by a.id",
    ):
      top.add r
    check top.mapIt(it[1]) == got.mapIt(foldText(sportParts(it[1]).sport))
      # (the sport compared is what the sport shown says, folded: "Cycling" is "cycling")
