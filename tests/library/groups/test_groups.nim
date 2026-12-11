import std/unittest
import nimchoo/pkg/library/groups/groups

suite "groups: things joined in pairs":
  test "a chain of pairs is one group, in the order of the things":
    check groupsOf(@[1, 2, 3, 4, 5], @[(a: 3, b: 1), (a: 4, b: 3)]) ==
      @[@[1, 3, 4], @[2], @[5]]

  test "a pair with a thing not given links nothing":
    check groupsOf(@[1, 2], @[(a: 1, b: 9), (a: 9, b: 2)]) == @[@[1], @[2]]

  test "a pair given twice, or both ways, is one link":
    check groupsOf(@[1, 2], @[(a: 1, b: 2), (a: 2, b: 1), (a: 1, b: 2)]) == @[@[1, 2]]

  test "nothing, no groups":
    check groupsOf(newSeq[int](), @[]).len == 0

  test "each thing numbered by its group, in the order of the things":
    let groups = @[@[1, 3], @[2], @[5, 6]]
    check groupNumbers(@[1, 3, 2, 5, 6], groups) == @[0, 0, 1, 2, 2]
    check groupNumbers(@[6, 1, 2, 3], groups) == @[2, 0, 1, 0]
    expect AssertionDefect:
      discard groupNumbers(@[7], groups)
