import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[line, markup, tabular]
import nimchoo/pkg/library/ui/[inset, laidout, window]
import ../../support/[laid, rooms]

func picture(chosen: Option[About]): Pictured =
  Pictured(
    lines: newSeqWith(6, plain("#".repeat(24))),
    chosen: chosen.map(
      func (a: About): Slice[int] =
        0 .. 3
    ),
  )

func text(n: int, room: Room): Laid =
  ## A title over a table of `n` rows, the odd ones about something, each naming it in its second column.
  var g = grid(@["when", "what"])
  var about: seq[Option[About]]
  for k in 1 .. n:
    g.rows.add row(@[plain("day"), plain("climb " & $k)], id = some(int64(k)))
    about.add(
      if k mod 2 == 1:
        some(stretch(1, float(k), float(k + 1)))
      else:
        none(About)
    )
  textOf(@[], room).titled(plain("The Title"), room) &
    tableOf(
      ruledRows(g, room.boundless),
      room,
      some(Things(subject: "climbs", column: 1)),
      about = about,
    )

suite "inset: a picture over the page":
  let room: Room = (80, 24)
  let
    ofPage =
      Inset(name: "map", key: 'm', page: some(Thing(subject: "activities", id: 9)))
    ofRow = Inset(name: "map", key: 'm', subjects: @["climbs"])
  func shown(v: View, room: Room, i = ofPage, p = some(Picture(picture))): seq[string] =
    page(v.showing, v.at, Around(), room, v.cursor)
      .insetOver(v.titleOf(room), i, p, v.pointing(room), room)
      .mapIt(it.text)

  test "it leaves the title, the status line and the page round it in sight":
    let v = opened(text(40, room).fixed, Choices(), room)
    let p = v.shown(room)
    check p.len == 24
    check p[0].startsWith("The Title")
    check p[^1].endsWith("? keys")
    check p.countIt("#".repeat(24) in it) == 6
    check p.anyIt("day" in it and "#" in it)

  test "the title stays when the page is scrolled down":
    var v = opened(text(40, room).fixed, Choices(), room)
    v = v.stepped(mvEnd, room)
    check v.at.top > 0
    check v.shown(room)[0].startsWith("The Title")

  test "its heading is the thing the cursor's row names, if that is on it; otherwise its own name":
    let laid = text(4, room).fixed
    proc headed(line: int): string =
      var v = opened(laid, Choices(), room)
      v.cursor = some((line, 0))
      v.shown(room).filterIt("┌" in it)[0]

    check "┌ climb 1 ─" in headed(2)
    check "┌ map ─" in headed(3) # (about nothing)
    check "┌ map ─" in headed(1) # (the headings)

  test "of the row's own thing, its heading is the row, whatever it is about; the window says which thing that is":
    var v = opened(text(4, room).fixed, Choices(), room)
    v.cursor = some((3, 0))
    check v.pointing(room).thing == some(Thing(subject: "climbs", id: 2))
    check v.shown(room, ofRow).anyIt("┌ climb 2 ─" in it)
    v.cursor = some((1, 0)) # (the headings)
    check v.pointing(room).thing.isNone

  test "with the cursor on a row that names nothing it can draw the box is there, as large, and empty":
    var v = opened(text(4, room).fixed, Choices(), room)
    let size = insetSize(room).get
    v.cursor = some((1, 0)) # (the headings)
    check ofRow.thingOf(v.pointing(room)).isNone
    let p = v.shown(room, ofRow, none(Picture))
    check p.anyIt("┌ map ─" in it)
    check p.countIt("│ " & " ".repeat(size.columns) & " │" in it) == size.rows
    v.cursor = some((3, 0))
    check ofRow.thingOf(v.pointing(room)) == some(Thing(subject: "climbs", id: 2))
    let tags = Inset(name: "map", key: 'm', subjects: @["tags"])
    check tags.thingOf(v.pointing(room)).isNone
    check ofPage.thingOf(v.pointing(room)) == ofPage.page

  test "the size is most of the window, no wider than twice as wide as high; none in a small one":
    for (columns, rows) in [(80, 24), (110, 34), (200, 50), (40, 60)]:
      let size = insetSize((columns, rows)).get
      check size.columns + 4 <= columns * 8 div 10
      check size.rows + 2 <= (rows - 1) * 8 div 10
      check size.columns <= 4 * size.rows
    check insetSize((60, 9)).isNone
    check insetSize((30, 40)).isNone
    # (under the title in the smallest)
    let low = toSeq(1 .. 24).filterIt(insetSize((80, it)).isSome)[0]
    let v = opened(text(40, (80, low)).fixed, Choices(), (80, low))
    check v.shown((80, low))[0].startsWith("The Title")

  test "what cannot be drawn is said in the box":
    let v = opened(text(4, room).fixed, Choices(), room)
    let p = page(v.showing, v.at, Around(), room).insetOver(
        v.titleOf(room), ofPage, some(saying(~"no positions")), v.pointing(room), room
      )
    check p.anyIt("│ no positions │" in it.text)

  test "its key is among those that ? shows, and is none of the window's":
    let v = opened(text(4, room).fixed, Choices(), room)
    let m = Inset(name: "map", key: 'm', does: "a small map of it")
    let h = v.showing.helpOf(Around(insets: @[m]), searching = false)
    check h.own == @[('m', "a small map of it: show it, hide it")]
