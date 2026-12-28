## A text in the window, key by key (`ui/browsing`), as the terminal would send them.

import std/[math, options, sequtils, strutils, unittest]
import nimchoo/core/[keys, line, markup, tabular]
import nimchoo/pkg/library/ui/[bindings, browsing, inset, laidout, pages, window]
import ../../support/rooms

const r: Room = (60, 24)

func key(c: char): Key =
  Key(kind: kkChar, c: c)

func text(room: Room, folds: Choices): Laid =
  ## Forty climbs under a title, each a thing.
  var g = grid(@["climb"])
  for k in 1 .. 40:
    g.rows.add row(@[plain("climb " & $k)], id = some(int64(k)))
  textOf(@[], room).titled(plain("The Title"), room) &
    tableOf(
      ruledRows(g, room.boundless), room, some(Things(subject: "climbs", column: 0))
    )

func opened(around: Around, room = r, kept = Kept()): Browsing =
  begun(text, Choices(), around, kept, room)

func after(b: Browsing, keys: string, room = r): Browsing =
  ## After keys none of which leaves the text.
  result = b
  for c in keys:
    let next = result.pressed(key(c), room)
    doAssert next.kind == nxStay, "left by " & c.repr
    result = next.state

func shows(b: Browsing, text: string, room = r): bool =
  b.page(none(Shown), room).anyIt(text in it.text)

func left(b: Browsing, k: Key): Option[Move] =
  let next = b.pressed(k, r)
  if next.kind == nxLeave:
    result = some(next.left.move)

const middle = Around(path: @["activities"], place: some((1, 3)))

suite "browsing: leaving a text":
  test "n and p go to another text while there is one that way, else nothing":
    let first = opened(Around(place: some((0, 2))))
    let last = opened(Around(place: some((1, 2))))
    check first.left(key('n')) == some(mvNext) and first.left(key('p')).isNone
    check last.left(key('n')).isNone and last.left(key('p')) == some(mvPrevious)
    check opened(Around()).left(key('n')).isNone
    check opened(middle).left(Key(kind: kkEnd, shift: true)) == some(mvLast)

  test "space pages to the end, and then goes to the next text":
    var b = opened(middle)
    var pages = 0
    while b.left(key(' ')).isNone:
      b = b.after(" ")
      inc pages
    check pages > 0 and b.left(key(' ')) == some(mvNext)

  test "Esc goes back to the text before, and from the first leaves; q leaves from any":
    check opened(middle).left(key('\e')) == some(mvBack)
    check opened(Around()).left(key('\e')) == some(mvQuit)
    check opened(middle).left(key('q')) == some(mvQuit)
    check opened(middle).left(Key(kind: kkEnded)) == some(mvQuit)

  test "Enter on a name says what it opens; it comes back to where it was":
    let b = opened(middle).after("jj").pressed(Key(kind: kkDown), r).state
    let next = b.pressed(key('\r'), r)
    check next.kind == nxLeave and next.left.move == mvEnter
    check next.left.opening.get.thing.subject == "climbs"
    let again = begun(text, Choices(), middle, b.kept, r, resume = some(next.left.view))
    check again.view.cursor == b.view.cursor and again.view.at == b.view.at

suite "browsing: over the page":
  test "the box of keys: any key closes it, q too, and does nothing else; the end of the input leaves":
    let b = opened(middle).after("?")
    check b.shows("Shift Home End")
    for c in "qn/x":
      let closed = b.after($c)
      check not closed.shows("Shift Home End")
      check closed.view.at == b.view.at
    check b.left(Key(kind: kkEnded)) == some(mvQuit)
    check b.left(key('\x03')) == some(mvQuit)

  test "a key of the text's own is done, what it says shown until the next key":
    var done = false
    let own = OwnKey(
      key: 'M',
      does: "a map",
      act: proc(): Line =
        done = true
        plain("the map is open"),
    )
    let next = opened(Around(own: @[own])).pressed(key('M'), r)
    check next.kind == nxAct and not done
    let b = next.state.saying(next.act())
    check done and b.shows("the map is open")
    check b.pressed(Key(kind: kkInterrupted), r).state.shows("the map is open")
    check not b.after("j").shows("the map is open")

  test "a picture is shown by its key and hidden by it, on the next text too; not in a window too small":
    var drawn = 0
    let map = Inset(
      name: "map",
      key: 'm',
      does: "a small map",
      page: some(Thing(subject: "activities", id: 9)),
      draw: proc(t: Thing, behind: Behind, wider: float, columns, rows: int): Picture =
        inc drawn
        saying(~"here"),
    )
    let around = Around(insets: @[map])
    check opened(around).pictured(r).isNone
    let b = opened(around).after("m")
    let picture = b.pictured(r).get.drawnIn(r)
    check drawn == 1 and b.page(some(picture), r).anyIt("here" in it.text)
    check opened(around, kept = b.kept).pictured(r).isSome
    check opened(Around(), kept = b.kept).pictured(r).isNone # (it has none)
    check b.after("m").pictured(r).isNone
    # (`q` hides it, and then quits; the end of the input quits at once; Esc is as it was)
    check b.after("?").shows("hide the picture") and
      not opened(around).after("?").shows("hide the picture")
    let hidden = b.after("q")
    check hidden.pictured(r).isNone and hidden.view.cursor == b.view.cursor
    check hidden.left(key('q')) == some(mvQuit)
    check b.left(key('\x03')) == some(mvQuit) and
      b.left(Key(kind: kkEnded)) == some(mvQuit)
    check b.left(key('\e')) == some(mvQuit)
    check opened(Around(), kept = b.kept).left(key('q')) == some(mvQuit)
      # (asked for, but there is none over this text)
    let small: Room = (12, 5)
    check opened(around, small).after("m", small).kept.inset.isNone

  test "Z makes the picture wider and z closer again, not closer than its own; its own again if hidden, or of another":
    var last = 0.0
    let map = Inset(
      name: "map",
      key: 'm',
      does: "a small map",
      subjects: @["climbs"],
      draw: proc(t: Thing, behind: Behind, wider: float, columns, rows: int): Picture =
        last = wider
        saying(~"here"),
    )
    proc wide(b: Browsing): float =
      discard b.pictured(r).get.drawnIn(r)
      last.round(3)

    let b =
      opened(Around(insets: @[map])).after("m").pressed(Key(kind: kkDown), r).state
    check b.pictured(r).get.thing == some(Thing(subject: "climbs", id: 1))
    check b.wide == 1.0 and b.after("z").wide == 1.0
    check b.after("Z").wide == 1.414 and b.after("ZZ").wide == 2.0
    check b.after("ZZz").wide == 1.414
    check b.after("Z".repeat(30)).wide == 16.0
    check b.after("Z".repeat(30) & "z").wide < 16.0
    check not b.after("Z").pictured(r).get.isSame(b.pictured(r).get)
      # (it is drawn again)
    check b.after("Z?q").wide == 1.414
    check b.after("Zmm").wide == 1.0 and b.after("Zqm").wide == 1.0
    let other = b.after("Z").pressed(Key(kind: kkDown), r).state
    check other.pictured(r).get.thing == some(Thing(subject: "climbs", id: 2))
    check other.wide == 1.0
    check opened(Around(insets: @[map]), kept = b.after("Z").kept)
      .pressed(Key(kind: kkDown), r).state.wide == 1.0
    # (with no picture the keys do nothing, and are not listed)
    let bare = opened(Around(insets: @[map]))
    check bare.after("Zm").pressed(Key(kind: kkDown), r).state.wide == 1.0
    check b.after("?").shows("wider") and not bare.after("?").shows("wider")

suite "browsing: a search":
  test "Esc ends the search before it goes back; what was searched for is kept for the next text":
    let b = opened(middle).after("/climb 7\r")
    check b.kept.sought == "climb 7" and b.shows("/climb 7")
    let ended = b.after("\e")
    check not ended.shows("/climb 7")
    check ended.view.cursor == b.view.cursor
    check ended.left(key('\e')) == some(mvBack)
    let next = opened(middle, kept = b.kept).after("/\r")
    check next.view.cursor == b.view.cursor

  test "while it is typed the letters are text, and n and p are then the matches'":
    let b = opened(middle).after("/3")
    check b.after("n").shows("/3n")
    let found = b.after("\r")
    check found.left(key('n')).isNone
    check found.after("n").view.cursor != found.view.cursor
    check found.after("np").view.cursor == found.view.cursor

  test "in a window of another size it goes on, the cursor where it was":
    let b = opened(middle).after("/climb 30\r")
    let other: Room = (40, 10)
    let small = b.resized(other)
    check small.view.cursor == b.view.cursor
    check small.shows("/climb 30", other) and small.shows("climb 30", other)
    check small.page(none(Shown), other).len == 10
