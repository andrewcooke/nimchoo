## The subjects registry (subject/subjects.nim) and the activities as the default subject.

import std/[options, os, sequtils, unittest]
import nimchoo/core/[extension, line]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/[subjects, values]
import nimchoo/pkg/view/calendar/frames as calendarFrames
import nimchoo/pkg/view/map/frames as mapFrames
import nimchoo/pkg/view/plot/frames as plotFrames
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess

let dir = getTempDir() / "nch-test-subjects"

proc open(name: string): Session =
  createDir(dir)
  let path = dir / name & ".db"
  removeFile(path)
  openSession(path, allFragments, access = allAccess, extensions = extensions)

proc addSelected(s: Session, tag: string) =
  s.db.execute(
    "insert into file(user_id, name, sha256, imported_epoch) values (:userId, :name, :name, 0)",
    userId = s.userId,
    name = tag,
  )
  s.db.execute(
    "insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch) select max(id), 0, 0, 1, 0, 1 from file"
  )
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, max(id), (select count(*) from activity_selection where user_id = :userId) from activity",
    userId = s.userId,
  )

suite "subjects: the real registry":
  test "names are unique, and each has a summary":
    let all = extensions.get(subjectPoint)
    check all.mapIt(it.name).deduplicate.len == all.len
    check all.allIt(it.summary.len > 0 and it.name.len > 0)

  test "every contribution that names a subject names one that is registered":
    # (a subject is named by a string, so that a package need not depend on the one that manages it; a point whose
    # contributions name a subject belongs in this list)
    let names = extensions.get(subjectPoint).mapIt(it.name)
    proc named[T](point: ExtensionPoint[T]): seq[string] =
      for c in extensions.get(point):
        if c.subject notin names:
          result.add point.name & ": " & c.subject

    check named(plotFramePoint) & named(mapFramePoint) & named(calendarFramePoint) &
      named(summarySectionPoint) & named(valuePoint) == newSeq[string]()
    check extensions.get(plotFramePoint).len > 0

suite "subjects: the activities' selection":
  test "how many it holds follows the selection, and is the user's own":
    let s = open("sel")
    defer:
      s.close()
    let activities = extensions.get(subjectPoint).filterIt(it.name == "activities")[0]
    check activities.selected(s).len == 0
    s.addSelected("a")
    s.addSelected("b")
    check activities.selected(s).len == 2
    s.db.execute("insert into user(name) values ('bob')")
    let bob = openSession(
      dir / "sel.db",
      allFragments,
      some("bob"),
      access = allAccess,
      extensions = extensions,
    )
    defer:
      bob.close()
    check activities.selected(bob).len == 0

suite "subjects: choosing one by name, for every view":
  let all = @[Subject(name: "activities"), Subject(name: "climbs")]
  test "a name is lower case letters and digits":
    check isWord("climbs") and isWord("a1")
    for bad in ["", "Climbs", "a-b", "a b"]:
      check not isWord(bad)
  test "the positional SUBJECT is taken, once at a time":
    var names: seq[string]
    check takeSubject(names, "climbs").isNone and names == @["climbs"]
    check takeSubject(names, "No").isSome and names == @["climbs"]
  test "none given is the view's default; a name is found; another is not":
    check findSubject(all, none(string), "activities").get.name == "activities"
    check findSubject(all, none(string), "climbs").get.name == "climbs"
    check findSubject(all, some("climbs"), "activities").get.name == "climbs"
    check findSubject(all, some("nothing"), "activities").isNone
  test "what is said when there is none is the same for every view":
    check noSubject(all, some("nothing"), "a map", "activities").plainText ==
      "no subject 'nothing' (the subjects are `activities`, `climbs`)"
    check noSubject(all, none(string), "a map", "things").plainText ==
      "no subject 'things' (the subjects are `activities`, `climbs`)"
      # (a view whose default is not there: said, not a crash)
    check noSubject(@[], none(string), "a calendar", "activities").plainText ==
      "no subject can be shown on a calendar"
