import std/[options, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/activity/smallmap/drawing

const (columns, rows) = (40, 10)

func at(x, y: float): Point =
  ## A position near the equator, `x` and `y` in hundredths of a degree (about 1.1km).
  (lon: x / 100, lat: y / 100)

func styled(p: Pictured, style: string): seq[string] =
  ## Each row of the map, only what is in the style (spaces elsewhere).
  p.lines.mapIt(
    it.mapIt(
      if it.styles == @[anyStyle(style)]:
        it.text
      else:
        " ".repeat(@[it].width)
    ).join
  )

func used(rows: seq[string]): int =
  rows.join.replace(" ", "").len div "⠁".len

let across: Way = toSeq(0 .. 100).mapIt(at(float(it) / 10, 0)) ## a road going east
let area = areaRound(@[across], 2.0, columns, rows)

suite "smallmap: the drawing":
  test "every line is as wide as the map, whatever is on it":
    let p = area.mapOf(@[across], @[Name(name: "漢字", at: at(5, 2))])
    check p.lines.len == rows
    check p.lines.allIt(it.width == columns)
    check "漢字" in p.lines.mapIt(it.text).join

  test "the route is in the middle, so many times smaller than the map; north is up":
    let route = area.mapOf(@[across], @[]).styled("em")
    check route.countIt(it.strip.len > 0) == 1
    let line = route.filterIt(it.strip.len > 0)[0]
    check @[line].used in columns div 2 .. columns div 2 + 1
    check abs(
      (line.len - line.strip(trailing = false).len) -
        (line.len - line.strip(leading = false).len)
    ) <= 2
    let up: Way = @[at(0, 0), at(0, 4), at(10, 4)]
    let bent = areaRound(@[up], 1.0, columns, rows).mapOf(@[up], @[]).styled("em")
    let drawn = bent.filterIt(it.strip.len > 0)
    check drawn[0 .. 0].used > drawn[^1 .. ^1].used # (the road east is the northern one)

  test "a ride that went nowhere, or of one position, is still a map":
    for way in [@[at(0, 0)], @[at(0, 0), at(0, 0)]]:
      let p = areaRound(@[way], 1.1, columns, rows).mapOf(@[way], @[])
      check p.styled("em").used == 1

  test "with a part, that is bright and the rest is not, and its columns are said; off the map or with none, all is bright":
    let part = area.mapOf(@[across], @[], part = @[@[at(0, 0), at(5, 0)]])
    let (bright, dim) = (part.styled("em").used, part.styled("hide").used)
    check abs(bright - dim) <= 1
    check part.chosen.get.len == bright + 2 # (a disc at each end)
    let whole = area.mapOf(@[across], @[])
    check whole.chosen.isNone and whole.styled("hide").used == 0
    check area.mapOf(@[across], @[], part = @[@[at(500, 0)]]).chosen.isNone

suite "smallmap: the names":
  func names(p: Pictured): string =
    p.styled("place").mapIt(it.strip).filterIt(it.len > 0).join("|")

  test "those first come first, each once, up to seven, none over the route":
    let p = area.mapOf(
      @[across],
      @[
        Name(name: "On The Road", at: at(5, 0)),
        Name(name: "North", at: at(5, 4)),
        Name(name: "North", at: at(5, -4)),
        Name(name: "Far", at: at(500, 0)),
      ],
    )
    check p.names == "North|On The Road"
    check p.styled("em").used == area.mapOf(@[across], @[]).styled("em").used
    let many = toSeq(0 .. 8).mapIt(
        Name(name: "n" & $it, at: at(float(it mod 3) * 5, float(it div 3) * 2 + 1))
      )
    check area.mapOf(@[across], many).names.count("n") == 7

  test "beside its place, if the route goes up through it":
    let up: Way = @[at(5, -5), at(5, 5)]
    let a = areaRound(@[up], 1.0, columns, rows)
    let row = a.mapOf(@[up], @[Name(name: "Town", at: at(5, 0))]).lines.filterIt(
        "Town" in it.text
      )
    check row.len == 1
    check row[0].text.find("Town") > columns div 2

  test "one that is wider than the map is left out":
    check area.mapOf(@[across], @[Name(name: "x".repeat(41), at: at(5, 2))]).names == ""

suite "smallmap: the roads behind":
  func grid(n: int): seq[Way] =
    ## Roads up the map, `n` of them, all over it.
    toSeq(0 ..< n).mapIt(
      @[at(-5 + 20 * float(it) / float(n), -5), at(-5 + 20 * float(it) / float(n), 5)]
    )

  proc behind(rides: seq[seq[Way]]): int =
    var r = area.ridden
    for ways in rides:
      r.add ways
    area.mapOf(@[across], @[], some(r)).styled("hide").used

  test "where they leave room, every one is there, ridden once or often":
    let few = grid(4)
    check behind(@[few]) == behind(@[few, @[few[0]], @[few[0]]])
    check behind(@[few]) in 4 * (rows - 1) .. 4 * rows

  test "where they would fill the map, the most ridden, up to three tenths of it":
    let (all, main) = (grid(40), grid(4))
    let n = behind(@[all, main, main])
    check n in 1 .. 3 * columns * rows div 10
    check n <= 4 * rows

  test "a ride counts once in a place, however often it went there":
    let (all, main) = (grid(40), grid(4))
    let round = all & all & all # (three times over every road, in one ride)
    check behind(@[round, main]) == behind(@[all, main])

  test "roads that are all as ridden as each other are all there, if there are too many":
    check behind(@[grid(40)]) > 3 * columns * rows div 10

suite "smallmap: the discs":
  test "the start and the finish of a climb, or of the part of a ride; the start on top in one place; none of a whole ride":
    func ends(p: Pictured): seq[int] =
      ## The column of the start and of the finish.
      for style in ["start", "finish"]:
        for l in p.styled(style):
          if "●" in l:
            result.add l.split("●")[0].len

    let climb = area.mapOf(@[across], @[], ended = true)
    check climb.ends.len == 2 and climb.ends[0] < climb.ends[1]
    let back = area.mapOf(@[@[at(10, 0), at(0, 0)]], @[], ended = true)
    check back.ends == @[climb.ends[1], climb.ends[0]]
    let ways = @[@[at(2, 0), at(3, 0)], @[at(4, 0), at(6, 0)]] # (a break between)
    let part = area.mapOf(@[across], @[], part = ways).ends
    check part.len == 2
    check part[0] > climb.ends[0] and part[1] < climb.ends[1]
    check part[1] - part[0] in 7 .. 9
    check area.mapOf(@[across], @[]).ends.len == 0
    let round = area.mapOf(@[@[at(0, 0), at(5, 3), at(0, 0)]], @[], ended = true)
    check round.styled("start").join.count("●") == 1
    check round.styled("finish").join.count("●") == 0

  test "a home is marked where the route passes it, on the route; one that it does not pass is not there":
    proc home(at: Point): seq[string] =
      area.mapOf(@[across], @[], homes = @[at]).styled("home")

    let on = home(at(5, 0))
    check on.join.count("●") == 1
    check home(at(5, 0.2)) == on # (some 220m from the road)
    check home(at(5, 0.3)).join.count("●") == 0
    check home(at(5, 2)).join.count("●") == 0 # (on the map)
    check home(at(500, 0)).join.count("●") == 0

  test "homes are where more than one ride starts and ends, the most used first, in the middle of the ends":
    func rides(start, finish: float, n: int): seq[Ends] =
      ## `n` rides that end within some 100m.
      toSeq(0 ..< n).mapIt(
        (start: at(start, 0), finish: at(finish + 0.1 * float(it mod 2), 0))
      )

    let homes = homesOf(rides(0, 0, 2) & rides(5, 5, 4))
    check homes.len == 2
    check abs(homes[0].lon - 0.0505) < 1e-6 and abs(homes[1].lon - 0.0005) < 1e-6
    check homesOf(rides(0, 0, 1)).len == 0 and homesOf(@[]).len == 0
    check homesOf(rides(9, 0, 20)).len == 0 # (none starts where they end)

  test "however many rides start late in one place, it is no home":
    let late = toSeq(0 ..< 30).mapIt((start: at(0.4, 0), finish: at(0, 0)))
    let homes = homesOf(@[(start: at(0, 0), finish: at(0, 0))] & late & late[0 .. 0])
    check homes.len == 0 # (one start at the home itself)
    let known = homesOf(late & newSeqWith(2, (start: at(0, 0), finish: at(0, 0))))
    check known.len == 1 and abs(known[0].lon) < 1e-9
