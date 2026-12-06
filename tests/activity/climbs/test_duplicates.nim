import ../../support/climbrows
import ../../support/rooms
import nimchoo/pkg/resource/db/statement
import std/[sequtils, strutils, unittest]
import nimchoo/pkg/activity/climbs/duplicates
import nimchoo/pkg/activity/climbs/work
import nimchoo/pkg/resource/db/store
import nimchoo/core/[errors, line]
import ../../support/[climbdata, userdata]

suite "climbs: duplicates":
  test "a climb whose route cannot be read is an error, not an empty route":
    let s = fresh("dupsdamaged")
    defer:
      s.close()
    s.db.execute("insert into segment(length_m) values (1000)")
    s.db.climbOfLast(100.0, 5.0)
    expect StoreError:
      discard duplicateGroups(s)

  test "climbs that largely overlap are grouped, the most ridden first, with the command to hide the others":
    let s = fresh("dups")
    defer:
      s.close()
    addRide(s, "default", "long", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "short", 2_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    addRide(s, "default", "short2", 3_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    discard ensureClimbs(s)
    let groups = duplicateGroups(s)
    check groups.len == 1 and groups[0].members.len == 2
    check groups[0].members[0].efforts == 3 and groups[0].members[1].efforts == 1
      # the shorter one is the most ridden
    check groups[0].members[0].unique == 2 and groups[0].members[1].unique == 0
      # the two short rides matched only it; the long ride both
    let lines = duplicateLines(groups, 120).mapIt(it.text)
    check lines[0].startsWith("climbs that are nearly the same")
    check lines[2].contains("length/km") and lines[2].contains("unique / efforts")
      # (headings: the cells are bare numbers)
    check lines.anyIt(it.contains(" 2/3")) and lines.anyIt(it.contains(" 0/1"))
      # (the long ride also matched the short climb)
    check lines.filterIt(it.startsWith("hide:")) ==
      @["hide: nch climbs --edit 'NAME' --retire"]
        # one line, at the end, with NAME as the stand-in
    check lines[^1].startsWith("hide:")
    check groups[0].members[1].hideable and not groups[0].members[0].hideable
  test "climbs far apart, or one climb, are not duplicates":
    let s = fresh("nodups")
    defer:
      s.close()
    addRide(s, "default", "one", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "north", 2_000_000, 5.0, eastbound(5.0), northM = 5000.0)
    discard ensureClimbs(s)
    check s.count("segment") == 2
    check duplicateGroups(s).len == 0
    check duplicateLines(@[], 120).mapIt(it.text) ==
      @["no climbs overlap: nothing to tidy"]
  test "retired ones are in the report, marked, and are not offered again":
    let s = fresh("dupsretired")
    defer:
      s.close()
    addRide(s, "default", "long", 1_000_000, 5.0, eastbound(5.0))
    addRide(s, "default", "short", 2_000_000, 5.0, eastbound(5.0, to0 = 3500.0))
    discard ensureClimbs(s)
    s.db.execute("update segment set retired = 1 where id = 1")
    let lines = duplicateLines(duplicateGroups(s), 120).mapIt(it.text)
    check lines.anyIt(it.contains("retired")) and
      not lines.anyIt(it.contains("--retire"))

suite "climbs: duplicates, one line that shows how to hide":
  test "several groups: one hide line, at the end, with NAME as a stand-in":
    let groups = @[
      Group(
        members: @[
          Member(id: 1, name: "A₁", efforts: 5),
          Member(id: 2, name: "A₂", efforts: 2, hideable: true),
        ]
      ),
      Group(
        members: @[
          Member(id: 4, name: "B₁", efforts: 9),
          Member(id: 5, name: "B₂", efforts: 3, hideable: true),
        ]
      ),
    ]
    let lines = duplicateLines(groups, 120).mapIt(it.text)
    check lines.filterIt(it.startsWith("hide:")) ==
      @["hide: nch climbs --edit 'NAME' --retire"]
    check lines[^1] == "hide: nch climbs --edit 'NAME' --retire"
  test "nothing that can be hidden (all retired, or none a copy of a more ridden one): no hide line":
    let lines = duplicateLines(
        @[
          Group(
            members: @[
              Member(id: 1, name: "A₁", efforts: 5),
              Member(id: 2, name: "A₂", efforts: 2, retired: true, hideable: true),
            ]
          )
        ],
        120,
      )
      .mapIt(it.text)
    check not lines.anyIt(it.contains("hide:"))
