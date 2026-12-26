## Completing climbs by name (src/nimchoo/pkg/activity/climbs/completion.nim).

import std/unittest
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/activity/climbs/completion
import ../../support/[climbrows, completiondb]

proc addSector(s: Session, name: string, n = 1) =
  ## A climb with this name; `n` is its kept number (given when the climb is named: a second of the name is 2).
  s.db.execute(
    "insert into sector(length_m, name, name_n) values (1000, :name, :n)",
    name = name,
    n = n,
  )
  s.db.climbOfLast(100.0, 5.0)

suite "completing climbs":
  test "whole names, as shown: a name that is shared carries its kept number":
    let s = freshDb("climbs")
    s.addSector("Farellones")
    s.addSector("Farellones", 2)
    s.addSector("Cerro San Luis")
    s.addSector("Álamo")
    let g = s.completing()
    s.close()
    check completeClimbNames(g, "") ==
      @["Álamo", "Cerro San Luis", "Farellones₁", "Farellones₂"]
    check completeClimbNames(g, "far") == @["Farellones₁", "Farellones₂"]
    check completeClimbNames(g, "Cerro Sa") == @["Cerro San Luis"]
    check completeClimbNames(g, "alamo") == @["Álamo"]

  test "words of the names, for the option that takes text":
    let s = freshDb("climb-words")
    s.addSector("Farellones")
    s.addSector("Farellones", 2)
    s.addSector("Cerro San Luis")
    let g = s.completing()
    s.close()
    check completeClimbWords(g, "") ==
      @["Cerro", "Farellones₁", "Farellones₂", "Luis", "San"]
    check completeClimbWords(g, "s") == @["San"]
    check completeClimbWords(g, "l") == @["Luis"]
    check completeClimbWords(g, "x") == newSeq[string]()

  test "a climb with no name yet is not offered":
    let s = freshDb("climbs-unnamed")
    s.db.execute("insert into sector(length_m) values (1000)")
    s.db.climbOfLast(100.0, 5.0)
    let g = s.completing()
    s.close()
    check completeClimbNames(g, "") == newSeq[string]() # (nothing to type)

  test "a segment's name is not a climb's: neither its name nor its words are offered":
    let s = freshDb("climbs-not-segments")
    s.addSector("Farellones")
    s.db.execute("insert into sector(length_m, name) values (1000, 'Mirador Alto')")
    s.db.execute(
      "insert into segment(sector_id, path) values (last_insert_rowid(), '1')"
    )
    let g = s.completing()
    s.close()
    check completeClimbNames(g, "") == @["Farellones"]
    check completeClimbWords(g, "") == @["Farellones"]
