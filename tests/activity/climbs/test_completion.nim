## Completing climbs by name (src/nimchoo/pkg/activity/climbs/completion.nim).

import ../../support/climbrows
import std/unittest
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/activity/climbs/completion
import nimchoo/pkg/spine/user/session
import ../../support/completiondb

proc addSegment(s: Session, name: string, n = 1) =
  ## A climb with this name; `n` is its kept number (given when the climb is named: a second of the name is 2).
  s.db.execute(
    "insert into segment(length_m, name, name_n) values (1000, :name, :n)",
    name = name,
    n = n,
  )
  s.db.climbOfLast(100.0, 5.0)

suite "completing climbs":
  test "whole names, as shown: a name that is shared carries its kept number":
    let s = freshDb("climbs")
    s.addSegment("Farellones")
    s.addSegment("Farellones", 2)
    s.addSegment("Cerro San Luis")
    s.addSegment("Álamo")
    let g = s.completing()
    s.close()
    check completeClimbNames(g, "") ==
      @["Álamo", "Cerro San Luis", "Farellones₁", "Farellones₂"]
    check completeClimbNames(g, "far") == @["Farellones₁", "Farellones₂"]
    check completeClimbNames(g, "Cerro Sa") == @["Cerro San Luis"]
    check completeClimbNames(g, "alamo") == @["Álamo"]

  test "words of the names, for the option that takes text":
    let s = freshDb("climb-words")
    s.addSegment("Farellones")
    s.addSegment("Farellones", 2)
    s.addSegment("Cerro San Luis")
    let g = s.completing()
    s.close()
    check completeClimbWords(g, "") ==
      @["Cerro", "Farellones₁", "Farellones₂", "Luis", "San"]
    check completeClimbWords(g, "s") == @["San"]
    check completeClimbWords(g, "l") == @["Luis"]
    check completeClimbWords(g, "x") == newSeq[string]()

  test "a climb with no name yet is offered as it is shown":
    let s = freshDb("climbs-unnamed")
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(100.0, 5.0)
    let g = s.completing()
    s.close()
    check completeClimbNames(g, "") == @["unnamed"]
