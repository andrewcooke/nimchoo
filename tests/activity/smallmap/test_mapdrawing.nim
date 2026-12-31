import std/[options, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/geo/position
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/activity/smallmap/drawing

const (columns, rows) = (40, 10)

func at(x, y: float): Position =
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

func drawn(
    a: Area,
    route: seq[Way],
    names: seq[Name] = @[],
    rides: seq[seq[Way]] = @[],
    bright = none(Bright),
): Pictured =
  ## The map of a ride over the roads of the rides: all of it bright, or a part.
  let back = a.backdrop(names, route, rides)
  if bright.isSome:
    back.mapOf(bright.get, route)
  else:
    back.mapOf(a.brightOf(route))

suite "smallmap: the drawing":
  test "every line is as wide as the map, whatever is on it":
    let p = area.drawn(@[across], @[Name(name: "漢字", at: at(5, 2))])
    check p.lines.len == rows
    check p.lines.allIt(it.width == columns)
    check "漢字" in p.lines.mapIt(it.text).join

  test "the route is in the middle, so many times smaller than the map; north is up":
    let route = area.drawn(@[across], @[]).styled("em")
    check route.countIt(it.strip.len > 0) == 1
    let line = route.filterIt(it.strip.len > 0)[0]
    check @[line].used + 2 in columns div 2 .. columns div 2 + 1 # (a disc at each end)
    check abs(
      (line.len - line.strip(trailing = false).len) -
        (line.len - line.strip(leading = false).len)
    ) <= 2
    let up: Way = @[at(0, 0), at(0, 4), at(10, 4)]
    let bent = areaRound(@[up], 1.0, columns, rows).drawn(@[up], @[]).styled("em")
    let drawn = bent.filterIt(it.strip.len > 0)
    check drawn[0 .. 0].used > drawn[^1 .. ^1].used # (the road east is the northern one)

  test "a ride that went nowhere, or of one position, is still a map":
    for way in [@[at(0, 0)], @[at(0, 0), at(0, 0)]]:
      let p = areaRound(@[way], 1.1, columns, rows).drawn(@[way], @[])
      check p.styled("start").used == 1 and p.styled("em").used == 0 # (under the disc)

  test "with a part, that is bright and the rest is not, and the map says so; off the map or with none, all is bright":
    let part =
      area.drawn(@[across], @[], bright = area.partOf(@[@[at(0, 0), at(5, 0)]]))
    let (bright, dim) = (part.styled("em").used, part.styled("hide").used)
    check abs(bright - dim) <= 1
    check part.marked and part.inSight.isNone # (a map does not move)
    let whole = area.drawn(@[across], @[])
    check not whole.marked and whole.styled("hide").used == 0
    check area.partOf(@[@[at(500, 0)]]).isNone

  test "in a band: what was mostly in it, in its colour, the rest dim; the discs the ride's; nowhere, all dim":
    # (east for 100s and back for 100s: on the first half of the road a half of the time in each)
    let ride: seq[Timed] = @[
      toSeq(0 .. 200).mapIt(
        (
          at: across[
            if it <= 100:
              it
            else:
              200 - it
          ],
          t: float(it),
        )
      )
    ]
    proc shown(bands: Bands): Pictured =
      let chosen =
        About(kind: abBand, bands: bands, band: 2, styles: @[styleName"code"])
      area.drawn(@[across], @[], bright = some(area.bandOf(ride, chosen)))

    func band(start, finish: float, n: int): tuple[extent: Extent, band: int] =
      (Extent(start: start, finish: finish), n)

    let half = shown(@[band(0, 50, 1), band(50, 145, 2), band(145, 200, 1)])
    let (lit, dim) = (half.styled("code").used, half.styled("hide").used)
    check lit > 0 and abs(lit - dim) <= 2 and half.styled("em").used == 0
    check half.styled("start").used == 1 # (out and back: the green over the red)
    let none = shown(@[band(0, 200, 1), band(200, 201, 2)])
    check none.styled("code").used == 0 and none.styled("em").used == 0
    check none.styled("hide").used > 0 and none.marked

  test "in a band: no holes where the positions are sparse":
    let ride: seq[Timed] = @[@[(at: at(0, 0), t: 0.0), (at: at(10, 0), t: 60.0)]]
    let chosen = About(
      kind: abBand,
      bands: @[(Extent(start: 0, finish: 60), 1)],
      band: 1,
      styles: @[styleName"code"],
    )
    let p = area.drawn(@[across], @[], bright = some(area.bandOf(ride, chosen)))
    check p.styled("code").used > 0 and p.styled("hide").used == 0

suite "smallmap: the names":
  func names(p: Pictured): string =
    p.styled("place").mapIt(it.strip).filterIt(it.len > 0).join("|")

  test "those first come first, each once, up to seven, none over the route":
    let p = area.drawn(
      @[across],
      @[
        Name(name: "On The Road", at: at(5, 0)),
        Name(name: "North", at: at(5, 4)),
        Name(name: "North", at: at(5, -4)),
        Name(name: "Far", at: at(500, 0)),
      ],
    )
    check p.names == "North|On The Road"
    check p.styled("em").used == area.drawn(@[across], @[]).styled("em").used
    let many = toSeq(0 .. 8).mapIt(
        Name(name: "n" & $it, at: at(float(it mod 3) * 5, float(it div 3) * 2 + 1))
      )
    check area.drawn(@[across], many).names.count("n") == 7

  test "beside its place, if the route goes up through it":
    let up: Way = @[at(5, -5), at(5, 5)]
    let a = areaRound(@[up], 1.0, columns, rows)
    let row = a.drawn(@[up], @[Name(name: "Town", at: at(5, 0))]).lines.filterIt(
        "Town" in it.text
      )
    check row.len == 1
    check row[0].text.find("Town") > columns div 2

  test "one that is wider than the map is left out":
    check area.drawn(@[across], @[Name(name: "x".repeat(41), at: at(5, 2))]).names == ""

suite "smallmap: the roads behind":
  func grid(n: int): seq[Way] =
    ## Roads up the map, `n` of them, all over it.
    toSeq(0 ..< n).mapIt(
      @[at(-5 + 20 * float(it) / float(n), -5), at(-5 + 20 * float(it) / float(n), 5)]
    )

  proc behind(rides: seq[seq[Way]]): int =
    area.drawn(@[across], rides = rides).styled("ctxt").used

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

  test "a ride is over them, in a style of its own, and they are the same roads":
    let (roads, ride) = (grid(4), @[@[at(-4, 3), at(14, 3)]])
    let back = area.backdrop(@[], @[across], @[roads])
    let (alone, under) =
      (back.mapOf(area.brightOf(@[across])), back.mapOf(area.brightOf(@[across]), ride))
    check alone.styled("hide").used == 0 and not alone.marked
    check under.marked
    check under.styled("em") == alone.styled("em")
    check under.styled("hide").countIt(it.strip.len > 0) == 1 # (the ride, a line across)
    let covered = under.styled("hide").join
    let (before, after) = (alone.styled("ctxt").used, under.styled("ctxt").used)
    check covered.strip.len > 0 and before - after in 1 .. 4 # (where they cross)

suite "smallmap: the discs":
  test "the start and the finish of the route, or of the part if there is one; the start alone if they are in one place":
    func ends(p: Pictured): seq[int] =
      ## The column of the start and of the finish.
      for style in ["start", "finish"]:
        for l in p.styled(style):
          if "●" in l:
            result.add l.split("●")[0].len

    let climb = area.drawn(@[across], @[])
    check climb.ends.len == 2 and climb.ends[0] < climb.ends[1]
    let back = area.drawn(@[@[at(10, 0), at(0, 0)]], @[])
    check back.ends == @[climb.ends[1], climb.ends[0]]
    let ways = @[@[at(2, 0), at(3, 0)], @[at(4, 0), at(6, 0)]] # (a break between)
    let part = area.drawn(@[across], @[], bright = area.partOf(ways)).ends
    check part.len == 2
    check part[0] > climb.ends[0] and part[1] < climb.ends[1]
    check part[1] - part[0] in 7 .. 9
    let round = area.drawn(@[@[at(0, 0), at(5, 3), at(0, 0)]], @[])
    check round.styled("start").join.count("●") == 1
    check round.styled("finish").join.count("●") == 0
