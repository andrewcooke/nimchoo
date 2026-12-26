import std/[options, sequtils, unicode, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/ui/laidout
import nimchoo/pkg/activity/altitude/profile
import nimchoo/pkg/activity/sectors/[effortpicture, gap]

func pass(at: float, up: float, metres = 1000): Pass =
  ## An effort `metres` long that climbs `up` metres from 500m.
  let n = metres div int(stepM)
  let steps = toSeq(0 .. n).mapIt(float(it))
  Pass(
    ride: 1,
    at: at,
    elev: steps.mapIt(500.0 + up * it / float(n)),
    trace:
      Trace(lon: newSeq[float](n + 1), lat: steps.mapIt(it * stepM / 111_195), t: steps),
  )

func on(p: Pass): Option[About] =
  some(stretch(p.ride, p.at, p.at + 100))

func texts(p: Pictured): seq[string] =
  p.lines.mapIt(it.text)

suite "sectors: the profile of the effort the cursor is on":
  let (a, b) = (pass(1000, 50), pass(2000, 80, 1200))
  let picture = effortPicture(@[a, b], 0, 80, unbounded)

  test "the effort of the row; with none, the one the others are compared with":
    check picture(a.on).texts != picture(b.on).texts
    check picture(none(About)).texts == picture(a.on).texts
    # (the profile, above the gap, which is beside another)
    check effortPicture(@[a, b], 1, 80, unbounded)(none(About)).texts[0 .. ^3] ==
      picture(b.on).texts[0 .. ^3]

  test "every effort is in one frame, at one scale: the same lines, heights, axis and distances, none moved sideways":
    let (one, other) = (picture(a.on), picture(b.on))
    check one.lines.len == other.lines.len
    check one.lines[^4 .. ^3] == other.lines[^4 .. ^3]
    check one.texts[0][0 ..< 4] == other.texts[0][0 ..< 4]
    check one.marked and one.inSight.isNone and other.inSight.isNone

  test "under it, how far ahead or behind of the one compared with; not if there is no other":
    let alone = effortPicture(@[b], 0, 80, unbounded)
    check alone(b.on).lines.len ==
      effortPicture(@[b, b], 0, 80, unbounded)(b.on).lines.len - 2
    let gap = picture(b.on).lines[^2 .. ^1]
    check gap != picture(a.on).lines[^2 .. ^1]
    # (level with itself: one colour, that of no gap)
    check effortPicture(@[a, b], 1, 80, unbounded)(b.on).lines[^2 .. ^1].concat
      .filterIt(it.styles.len == 2)
      .allIt($it.styles[1] == "0.50")

  test "as wide as the window, printed as wide as a small one":
    for columns in [40, 80, 173]:
      let drawn = effortPicture(@[a, b], 0, columns, unbounded)(b.on)
      check drawn.texts[^4].runeLen in columns - 1 .. columns
      check drawn.texts.allIt(it.runeLen <= columns)
    check effortPicture(@[a, b], 0, unbounded, unbounded)(b.on).texts ==
      picture(b.on).texts

  test "of two that began at once (one ride recorded by two devices), the one of the row's ride":
    var other = pass(1000, 80, 1200)
    other.ride = 2
    let both = effortPicture(@[a, other], 0, 80, unbounded)
    check both(a.on).texts != both(other.on).texts
    check both(none(About)).texts == both(a.on).texts

  test "the gap goes as far as the profile, closer than the steps it is matched at too":
    for metres in [300, 1200, 20_000]:
      let (one, two) = (pass(1000, 50, metres), pass(2000, 50, metres))
      let drawn = effortPicture(@[one, two], 0, 80, unbounded)(two.on).lines
      let gap = drawn[^2 .. ^1].filterIt(it.anyIt(it.styles.len == 2))
      check gap.len == 1 and gap[0].text.runeLen in 79 .. 80
      check gap[0].countIt(it.styles == @[styleName"hide"]) <= 1

  test "in the rows there are":
    for rows in 5 .. 12:
      check effortPicture(@[a, b], 0, 80, rows)(none(About)).lines.len <= rows

  test "an effort whose ride has no heights is blank, in as many lines":
    let missing = picture(some(stretch(1, 5, 6)))
    check missing.lines.len == picture(a.on).lines.len
    check missing.overview.isNone # (it is all in sight)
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
    let got = ride.passIn(1, Extent(start: 90, finish: 504)).get
    check got.elev == newSeqWith(10, 10.0) & newSeqWith(5, 20.0)
    check ride.passIn(1, Extent(start: 200, finish: 300)).isNone
    check @[profile(0, 100, NaN)].passIn(1, Extent(start: 0, finish: 50)).isNone
