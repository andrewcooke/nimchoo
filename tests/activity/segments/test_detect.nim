## Finding the stretches ridden often (segments/detect.nim): made-up visits to the cells of the grid.

import std/[algorithm, sequtils, strutils, tables, unittest]
import nimchoo/core/ids
import nimchoo/pkg/library/geo/cells
import nimchoo/pkg/activity/segments/detect

const iy0 = 90 * 1024 # (the equator)

proc ride(id: int, xs: seq[int], iy = iy0, t0 = 0): seq[Visit] =
  ## Visits to the fine cells `xs` along a row, ten seconds each.
  for k, x in xs:
    let t = int64(t0 + 10 * k)
    result.add (ActivityId(id), cell(x, iy), t, t + 9)

proc rides(visits: seq[seq[Visit]]): Ridden =
  blocksOf(visits.concat)

func east(a, b: int): seq[int] =
  toSeq(a .. b)

func west(a, b: int): seq[int] =
  toSeq(countdown(b, a))

func coarse(xs: seq[int], iy = iy0): seq[Cell] =
  ## The coarse cells of fine ones along a row, each once.
  for x in xs:
    let c = coarsen(cell(x, iy), bits)
    if result.len == 0 or result[^1] != c:
      result.add c

suite "segments: finding the chains":
  test "a ride's visits to the fine cells of one coarse cell are one block":
    let r = blocksOf(ride(1, @[0, 1, 2, 3, 3]))
    check r[ActivityId(1)].mapIt(it.fine) == @[2, 3] # (0 and 1; 2, 3 and 3 again)
    check r[ActivityId(1)][0].tIn == 0 and r[ActivityId(1)][0].tOut == 19

  test "a road ridden by ten rides is a chain; by nine it is not":
    var ten: seq[seq[Visit]]
    for i in 1 .. 10:
      ten.add ride(i, east(0, 41))
    check chainsOf(rides(ten), 10) == @[coarse(east(0, 41))]
    check chainsOf(rides(ten[0 .. 8]), 10).len == 0

  test "a road ridden both ways is a chain each way, the way straight back no junction":
    var both: seq[seq[Visit]]
    for i in 1 .. 10:
      both.add ride(i, east(0, 41))
      both.add ride(100 + i, west(0, 41))
    let chains = chainsOf(rides(both), 10)
    check chains.len == 2
    check coarse(east(0, 41)) in chains and coarse(west(0, 41)) in chains

  test "a chain ends at a junction, but not at a weak branch beside a strong road":
    var turning: seq[seq[Visit]]
    for i in 1 .. 10:
      turning.add ride(i, east(0, 41))
      var v = ride(100 + i, east(0, 21))
      for k in 1 .. 20:
        v.add (
          ActivityId(100 + i),
          cell(21, iy0 + k),
          int64(1000 + 10 * k),
          int64(1009 + 10 * k),
        )
      turning.add v
    let chains = chainsOf(rides(turning), 10)
    check chains.len == 3 # to the junction, on from it, and north from it
    check coarse(east(0, 21)) in chains
    # with forty rides straight on, the ten turning are a quarter of the busiest way: the turn is noise, and the road is
    # not cut there (the branch beyond the turn is a road of its own, ridden ten times)
    var strong = turning
    for i in 11 .. 40:
      strong.add ride(i, east(0, 41))
    let unbroken = chainsOf(rides(strong), 10)
    check unbroken.len == 2 and coarse(east(0, 41)) in unbroken

  test "a strong road is one chain at a high limit, and cut by a turn ridden less at a lower":
    var visits: seq[seq[Visit]]
    for i in 1 .. 30:
      visits.add ride(i, east(0, 41))
    for i in 1 .. 10:
      var v = ride(100 + i, east(0, 21))
      for k in 1 .. 20:
        v.add (
          ActivityId(100 + i),
          cell(21, iy0 + k),
          int64(1000 + 10 * k),
          int64(1009 + 10 * k),
        )
      visits.add v
    check chainsOf(rides(visits), 20) ==
      @[coarse(east(0, 41))] # (the turn, ten rides, is under the limit)
    check chainsOf(rides(visits), 10).len == 3 # (to the turn, on from it, and north)
    check ladder == ladder.sorted(Descending) # (the strongest first)

  test "the passes through a chain, and the one of median length first":
    var visits: seq[seq[Visit]]
    for i in 1 .. 10:
      visits.add ride(i, east(0, 41), t0 = 1000 * i)
    let r = rides(visits)
    let chain = chainsOf(r, 10)[0]
    let passes = passesOf(chain, r, startsOf(r))
    check passes.len == 10
    let p = passes[0]
    check p.leadIn == 1000 and p.start == 1019 and p.finish == 1400 and p.leadOut == 1419
      # (in the first cell from 0 to 19 s, the last from 400 s)
    check p.fine == 38 # (the cells between the first two and the last two)
    check byMedian(passes)[0].start == passes[^1].start # (all alike: the latest first)
    check abs(chain.lengthM - 20 * 217.2) < 2
      # (20 steps of a coarse cell, 2/1024 degree)
    check keyOf(chain) == chain.mapIt($int64(it)).join(",")
