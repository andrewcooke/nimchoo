## Fuzzing of the vector tile reader (`readTile`), which reads tiles from a map server: damaged tiles must end in success
## or a `VectorTileError`, never in a Defect or in a long wait.  Fixed seed; a failing input is saved.
##
## NCH_FUZZ_ROUNDS (default 60) scales the length: 40 tiles per round.

import std/[monotimes, os, random, strutils, tables, times, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/vectortile/vectortile
import ../../support/[fuzzfiles, tilemake]

proc damage(r: var Rand, t: string): string =
  ## A few bytes changed, inserted or taken out, and sometimes the tile cut short.
  result = t
  for _ in 0 .. r.rand(4):
    if result.len == 0:
      break
    let at = r.rand(result.high)
    case r.rand(3)
    of 0, 1:
      result[at] = char(r.rand(255))
    of 2:
      result.insert($char(r.rand(255)), at)
    else:
      result.delete(at .. at)
  if r.rand(4) == 0 and result.len > 0:
    result.setLen(r.rand(result.high))

proc useTile(t: string) {.raises: [VectorTileError].} =
  ## Everything the program does with a tile: read its layers, their values, and where their points are.
  for layer in readTile(t, ["transportation_name", "building"]):
    for f in layer.features:
      discard f.text("name")
      for part in f.parts:
        for p in part:
          discard lonLat(14, 8297, 5635, layer.extent, p)

suite "vector tile fuzzing":
  let rounds = parseInt(getEnv("NCH_FUZZ_ROUNDS", "60"))

  test "damaged tiles end in success or a VectorTileError, and quickly":
    let original = roadsTile()
    var r = initRand(20261215)
    var failures: Table[string, string] # what was wrong -> where the input was saved
    var runs, ok = 0
    for round in 0 ..< rounds * 40:
      let t = r.damage(original)
      inc runs
      var what = ""
      let started = getMonoTime()
      try:
        useTile(t)
        inc ok
      except VectorTileError:
        discard
      except Exception as e: # the point of the test: nothing else may be raised
        what = signatureOf(e)
      if what == "" and (getMonoTime() - started).inMilliseconds > 2000:
        what = "took more than 2 s"
      if what != "" and what notin failures:
        var data = newSeq[byte](t.len)
        for i, c in t:
          data[i] = byte(c)
        failures[what] = saveFailure("vectortile", "tile", round, data, ".mvt")
    checkpoint $runs & " tiles, " & $ok & " read"
    for what, saved in failures:
      checkpoint what & "  (saved: " & saved & ")"
    check failures.len == 0
    check ok > 0 and ok < runs # (some damage is harmless, most is not)

  test "tiles that once broke the reader end in success or a VectorTileError":
    for path in savedFailures("vectortile", ".mvt"):
      try:
        useTile(readFile(path))
      except VectorTileError:
        discard
