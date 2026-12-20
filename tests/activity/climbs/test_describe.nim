import std/[options, sequtils, unittest]
import nimchoo/core/line
import nimchoo/pkg/activity/climbs/describe

let san = ClimbInfo(
  name: "Cerro San Luis₄",
  category: some("4"),
  lengthM: 500.0,
  gainM: 89.4,
  gradient: 17.8,
)

suite "climbs: saying a climb":
  test "the cells, to be lined up":
    check climbCells(san).mapIt(it.markupOf) ==
      @["Cerro San Luis₄", "4", "0.5<unit km>", "+89<unit m>", "17.8<unit %>"]
  test "a big one, and one with no category (a dash)":
    check climbCells(
      ClimbInfo(
        name: "Farellones₁",
        category: some("HC"),
        lengthM: 16710.0,
        gainM: 1211.0,
        gradient: 7.2,
      )
    )
      .mapIt(it.markupOf) ==
      @["Farellones₁", "HC", "16.7<unit km>", "+1,211<unit m>", "7.2<unit %>"]
    check climbCells(
      ClimbInfo(name: "unnamed", lengthM: 1400.0, gainM: 80.0, gradient: 5.8)
    )
      .mapIt(it.markupOf) ==
      @["unnamed", "-", "1.4<unit km>", "+80<unit m>", "5.8<unit %>"]
