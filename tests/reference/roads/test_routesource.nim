## Where the cycle routes come from (reference/roads/routesource.nim): a tile and a list in Waymarked Trails' shape,
## read; and damaged ones, which must come to none, never to a Defect.  Fixed seed; a failing input is saved.
##
## NCH_FUZZ_ROUNDS (default 60) scales the length: 40 inputs per round.

import std/[math, options, os, random, strutils, tables, unittest]
import nimchoo/pkg/reference/roads/[routesource, tilefile]
import ../../support/fuzzfiles

const
  # two pieces: one of routes 1 and 2, one (two lines) of route 3; a guidepost, a point, is not a route
  tile* =
    """{"type":"FeatureCollection","crs":{"type":"name","properties":{"name":"EPSG:3857"}},"features":[
    {"type":"Feature","properties":{"type":"way","top_relations":[1],"child_relations":[2],"shields":[],"style":null,"class":1},
     "geometry":{"type":"LineString","coordinates":[[0,0],[1000,0],[2000,500]]}},
    {"type":"Feature","properties":{"type":"way","top_relations":[3],"child_relations":[]},
     "geometry":{"type":"MultiLineString","coordinates":[[[0,0],[0,1000]],[[0,2000],[0,3000]]]}},
    {"type":"Feature","properties":{"type":"guidepost","name":"a post"},
     "geometry":{"type":"Point","coordinates":[10,10]}}]}"""
  # route 2 has only a number, so no name
  list* = """{"relations":[1,2,3],"results":[
    {"type":"relation","id":1,"ref":"M42K","name":"Mapocho 42k","group":"REG"},
    {"type":"relation","id":2,"ref":"636","group":"NAT"},
    {"type":"relation","id":3,"name":" Ciclovía Alameda ","group":"LOC"}]}"""

suite "cycle routes: reading the source":
  test "a tile's lines, with the routes each is part of, in degrees":
    let pieces = piecesOf(tile).get
    check pieces.len == 3 # (the guidepost is not a line)
    check pieces[0].routes == @[1'i64, 2]
    check pieces[0].points[0] == (0.0, 0.0)
    check abs(pieces[0].points[1].lon - 1000.0 / 6378137.0 * 180 / PI) < 1e-9
    check pieces[1].routes == @[3'i64] and pieces[2].points[0].lat > 0
  test "the names and networks of the named routes; one with only a number is left out":
    let names = namesOf(list).get
    check names.len == 2
    check names[1] == ("Mapocho 42k", "REG") and names[3] == (
      "Ciclovía Alameda", "LOC"
    )
  test "the routes' lines are the pieces of each named route":
    let roads = routesFrom(piecesOf(tile).get, namesOf(list).get)
    check roads.len == 3
    check roads[0].name == "Mapocho 42k" and roads[0].class == "REG"
    check roads[1].name == "Ciclovía Alameda" and roads[2].name == "Ciclovía Alameda"
  test "what is not a tile or a list is none":
    for text in [
      "", "[]", "{}", "{\"features\": 3}", "not json",
      "{\"features\":[{\"geometry\":{\"type\":\"LineString\",\"coordinates\":[[\"a\",1],[2,3]]},\"properties\":{}}]}",
    ]:
      check piecesOf(text).isNone
    for text in ["", "{}", "{\"results\":[{\"id\":\"x\"}]}"]:
      check namesOf(text).isNone
    check piecesOf("""{"features":[]}""").get.len == 0

const
  changes = "{}[],:\"0123456789-.eE ab" ## what a character is changed to
  inserted = "{}[],:\"0-.e" ## what is put in

proc damage(r: var Rand, t: string): string =
  ## A few characters changed, inserted or taken out, and sometimes the text cut short.
  result = t
  for _ in 0 .. r.rand(4):
    if result.len == 0:
      break
    let at = r.rand(result.high)
    case r.rand(3)
    of 0, 1:
      result[at] = changes[r.rand(changes.high)]
    of 2:
      result.insert($inserted[r.rand(inserted.high)], at)
    else:
      result.delete(at .. at)
  if r.rand(4) == 0 and result.len > 0:
    result.setLen(r.rand(result.high))

suite "cycle routes: fuzzing the source":
  let rounds = parseInt(getEnv("NCH_FUZZ_ROUNDS", "60"))

  test "damaged tiles and lists come to none or to routes, never to a Defect":
    var r = initRand(20261215)
    var failures: Table[string, string]
    var runs, read = 0
    for round in 0 ..< rounds * 40:
      let (t, l) = (r.damage(tile), r.damage(list))
      inc runs
      var what = ""
      try:
        let pieces = piecesOf(t)
        let names = namesOf(l)
        if pieces.isSome and names.isSome:
          inc read
          discard roadsText(routesFrom(pieces.get, names.get), routesKept)
      except Exception as e: # the point of the test: nothing may be raised
        what = signatureOf(e)
      if what != "" and what notin failures:
        failures[what] =
          saveFailure("routes", "tile", round, bytesOf(t & "\n" & l), ".json")
    for what, saved in failures:
      checkpoint what & "  (saved: " & saved & ")"
    check failures.len == 0
    check read > 0 and read < runs

  test "inputs that once broke the reader come to none or to routes":
    for path in savedFailures("routes", ".json"):
      let parts = readFile(path).split("\n", 1)
      discard piecesOf(parts[0])
      if parts.len > 1:
        discard namesOf(parts[1])
