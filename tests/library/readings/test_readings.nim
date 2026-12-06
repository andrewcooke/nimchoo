import std/[sets, unittest]
import nimchoo/pkg/library/readings/readings

suite "library: readings":
  test "each reading has a name of its own, a title and a unit":
    var names: HashSet[string]
    for rd in Reading:
      checkpoint $rd
      check rd.name.len > 0 and rd.name notin names
      check rd.title.len > 0 and rd.unit.len > 0
      names.incl rd.name
