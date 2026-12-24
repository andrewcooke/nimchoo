import std/[options, sequtils, unicode, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/activity/altitude/[drawing, profile]
import nimchoo/pkg/activity/sectors/[effortpicture, gap]

func pass(at: float, up: float, metres = 1000): Pass =
  ## An effort `metres` long that climbs `up` metres from 500m.
  let n = metres div int(stepM)
  let steps = toSeq(0 .. n).mapIt(float(it))
  Pass(
    at: at,
    elev: steps.mapIt(500.0 + up * it / float(n)),
    way:
      Way(lon: newSeq[float](n + 1), lat: steps.mapIt(it * stepM / 111_195), t: steps),
  )

func on(p: Pass): Option[Extent] =
  some(Extent(start: p.at, finish: p.at + 100))

func texts(p: Pictured): seq[string] =
  p.lines.mapIt(it.text)

suite "sectors: the profile of the effort the cursor is on":
  let (a, b) = (pass(1000, 50), pass(2000, 80, 1200))
  let picture = effortPicture(@[a, b], 0, unbounded)

  test "the effort of the row; with none, the one the others are compared with":
    check picture(a.on, 80).texts != picture(b.on, 80).texts
    check picture(none(Extent), 80).texts == picture(a.on, 80).texts
    # (the profile, above the gap, which is beside another)
    check effortPicture(@[a, b], 1, unbounded)(none(Extent), 80).texts[0 .. ^3] ==
      picture(b.on, 80).texts[0 .. ^3]

  test "every effort is in one frame, at one scale: the same lines, heights, axis and distances, none moved sideways":
    let (one, other) = (picture(a.on, 80), picture(b.on, 80))
    check one.lines.len == other.lines.len
    check one.lines[^4 .. ^3] == other.lines[^4 .. ^3]
    check one.texts[0][0 ..< 4] == other.texts[0][0 ..< 4]
    check one.chosen.isNone and other.chosen.isNone
    check one.texts[^4].strip.runeLen == 1200 div 50 + 1
      # (50m a character, as long as the longest)

  test "under it, how far ahead or behind of the one compared with; not if there is no other":
    check picture(a.on, 80).lines.len ==
      rowsOf(@[a, b].frameOf.heights, sectorScale.up) + 4
    let alone = effortPicture(@[b], 0, unbounded)
    check alone(none(Extent), 80).lines.len ==
      rowsOf(@[b].frameOf.heights, sectorScale.up) + 2
    let gap = picture(b.on, 80).lines[^2 .. ^1]
    check gap != picture(a.on, 80).lines[^2 .. ^1]
    # (level with itself: one colour, that of no gap)
    check effortPicture(@[a, b], 1, unbounded)(b.on, 80).lines[^2 .. ^1].concat
      .filterIt(it.styles.len == 2)
      .allIt($it.styles[1] == "0.50")

  test "the same however wide the window: it is scrolled, never scaled":
    check picture(b.on, 10).texts == picture(b.on, 200).texts

  test "in the rows there are, and never more than `mostRows` however high the window":
    let high = effortPicture(@[pass(0, 1000, 15_000)], 0, unbounded)
    check high(none(Extent), 80).lines.len in 20 .. 24
    for rows in 5 .. 12:
      check effortPicture(@[a, b], 0, rows)(none(Extent), 80).lines.len <= rows

  test "an effort whose ride has no heights is blank, in as many lines":
    let missing = picture(some(Extent(start: 5, finish: 6)), 80)
    check missing.lines.len == picture(a.on, 80).lines.len
    check missing.headline(0 .. 79).text.strip == ""
    check missing.headline(0 .. 79).text.runeLen == sparkColumns
    check missing.texts[1 ..^ 6].allIt(it.strip == "")

  test "what a ride has of an effort: from its start to its finish, over a break too; none without a height":
    func profile(t0: float, n: int, elev: float): Profile =
      Profile(
        step: stepM,
        elev: newSeqWith(n, elev),
        t: toSeq(0 ..< n).mapIt(t0 + float(it)),
        lon: newSeq[float](n),
        lat: newSeq[float](n),
      )

    let ride = @[profile(0, 100, 10.0), profile(500, 100, 20.0)]
    let got = ride.passIn(Extent(start: 90, finish: 504)).get
    check got.elev == newSeqWith(10, 10.0) & newSeqWith(5, 20.0)
    check ride.passIn(Extent(start: 200, finish: 300)).isNone
    check @[profile(0, 100, NaN)].passIn(Extent(start: 0, finish: 50)).isNone
