import std/[options, tables, unittest]
import nimchoo/pkg/library/lookup/lookup
import nimchoo/pkg/library/ride/sport
import nimchoo/pkg/format/fit/[activity, load, model]
import ../../support/choochoo

let p = loadProfile(sdkProfile)

suite "fit: a ride's recording":
  test "every sport of the program's has its FIT name in the profile, and each name is one sport's":
    var names: seq[string]
    for name in p.types.must("sport").toName.values:
      names.add name
    for k, n in sportNames:
      checkpoint $k
      check n in names
    for k, n in sportNames:
      for j, m in sportNames:
        check k == j or n != m

  test "a sport the program knows is its word; another is FIT's own; generic or none is not said":
    check sportWord("cycling") == some("cycling")
    check sportWord("running") == some($skRunning)
    check sportWord("open_water") == some("open_water")
    check sportWord("generic").isNone
    check sportWord("").isNone
