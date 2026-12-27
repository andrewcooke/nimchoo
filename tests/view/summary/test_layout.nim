import std/[options, sequtils, strutils, tables, unittest]
import nimchoo/core/[line, markup, tabular, theme]
import nimchoo/pkg/library/ui/[bindings, laidout, pages, screen, window]
import nimchoo/pkg/view/summary/[blocks, layout]
import ../../support/[laid, pieces, rooms]

func shown(name: string, pieces: seq[Piece]): Shown =
  Shown(name: name, pieces: pieces)

func lines(ls: seq[Line]): seq[Piece] =
  ls.mapIt(piece(it))

func head(name: string, figure = "", details = ""): Piece =
  ## A headline (drawn `<em name>: figure details`).
  headline(name, plain(figure), plain(details))

func texts(ls: seq[Line]): seq[string] =
  ls.mapIt(it.text)

let title = plain("title")

func document(title: Line, sections: seq[Shown], room: Room): Laid =
  ## As the window first shows it, no section's state chosen.
  layout.document(title, sections, room, Choices())

func choosing(n, selected: int, prefix = "r"): Grid =
  ## A table of `n` rows ("r1" ...), with headings, the first `selected` of them selected; each row's id 10 times its
  ## number.
  result = grid(@["name", "n"])
  for k in 1 .. n:
    result.rows.add row(
      @[plain(prefix & $k), plain($k)],
      (if k <= selected: @[styleName"select"] else: @[]),
      id = some(int64(10 * k)),
    )

func shownRows(v: View): seq[string] =
  ## The rows of the tables the window shows, by their first cell.
  v.showing.folded.linesOf.texts
    .filterIt(it.strip.startsWith("r") or it.strip.startsWith("q"))
    .mapIt(it.strip.splitWhitespace[0])

func header(v: View): string =
  v.showing.folded.linesOf[v.cursor.get.line].text

func table(prefix: string, n: int): seq[Piece] =
  ## A table of `n` rows ("p1" ...), with headings.
  @[piece(choosing(n, 0, prefix))]

func laidAs(ss: seq[Shown]): LaidAs =
  result = proc(room: Room, folds: Choices): Laid =
    layout.document(plain("title"), ss, room, folds)

suite "summary: printed or in the window, in colour, plain or as markup":
  for painting in [pnColour, pnPlain, pnMarkup]:
    test "the same lines printed and in the window, laid out alike: " & $painting:
      let paint = Paint(painting: painting)
      let room = room(60, painting.drawing)
      let d = document(title, @[shown("a", @[head("a", "text")] & table("r", 2))], room)
      let printed = d.linesOf.mapIt(render(it, paint))
      let windowed =
        painted(page(d.showing(room), Position(), Around(), room.high(20)), paint, 1000)
      let row = printed.filterIt("r1" in it)
      check row.len == 1 and row[0] in windowed
      check printed.anyIt(it.strip == "<em a>: text") == (painting == pnMarkup)
      check row[0].contains("<fill ") == (painting == pnMarkup)
        # (as markup, laid out as in colour: its gaps named)
      check windowed[^1].contains("<hide ") == (painting == pnMarkup)
        # (the window's own lines too)

suite "summary: a thing's text":
  test "the title, then each section after a blank line, the first too":
    let d = document(
      title,
      @[shown("a", @[head("a")] & lines(@[plain("a text")])), shown("b", @[head("b")])],
      40,
    )
    check d.linesOf[0].text == "title" & " ".repeat(35)
      # (in a window it runs to the edge, in the style of its end)
    let titled = document(~"<title title>", @[], 40).linesOf[0]
    check titled.text == "title" & " ".repeat(35)
    check titled[^1].styles.mapIt(string(it)) == @["fill", "title"]
    check document(~"<title title>", @[], unbounded).linesOf[0].text == "title"
    check d.linesOf.texts[1 ..^ 1] == @["", "a:", "a text", "", "b:"]
    check d.unfolded.sections.mapIt((it.name, it.first, it.kept)) ==
      @[("a", 1, @[2]), ("b", 4, @[5])]

  test "a blank line before each table, none after it nor between two tables; side by side they are one; none ends a section":
    let d = document(
      title,
      @[
        shown("a", lines(@[plain("a")]) & table("r", 1) & lines(@[plain("after")])),
        shown("b", @[head("b")] & lines(@[plain("b2")])),
        shown("c", table("s", 1) & table("t", 1)),
      ],
      unbounded,
    )
    check d.linesOf.texts ==
      @[
        "title", "", "a", "", "name  n", "r1    1", "after", "", "b:", "b2", "",
        "name  n", "s1    1", "name  n", "t1    1",
      ] # (two tables side by side are one; none after a table)

  test "no blank line between a headline and the table under it":
    let d = document(
      title, @[shown("a", @[head("a")] & table("r", 1) & table("s", 1))], unbounded
    )
    check d.linesOf.texts ==
      @["title", "", "a:", "name  n", "r1    1", "name  n", "s1    1"]

  test "the lines of a drawing hold no place of the cursor":
    let d = document(
      title,
      @[shown("a", @[head("a")] & @[drawing(@[plain("⠒⠒"), plain("⠉⠉")])])],
      40,
    )
    check d.linesOf.texts[1 ..^ 1] == @["", "a:", "⠒⠒", "⠉⠉"]
    let shown = d.folded(Choices(), room(40)) # (as the window shows it)
    check shown.linesOf.texts[3 .. 4] == @["⠒⠒", "⠉⠉"]
    check shown.placesOf(room(40)).mapIt(it.len)[3 .. 4] == @[0, 0]
    let wide = document(
      title,
      @[shown("a", @[head("a"), drawing(@[plain("⠒⠒⠒⠒"), plain("⠉")])])],
      40,
    )
    check wide.folded(Choices(), room(40)).widths[3 .. 4] ==
      @[4, 4] # (a drawing moves sideways as one: each line as wide as its widest)

  func profiled(rowsUp: int): seq[Shown] =
    ## A section with a picture 80 wide and `rowsUp` high (or as high as it may be), two whose rows are about parts of
    ## it, and one that has nothing to do with it.
    func draw(columns, rows: int, source: Option[Thing]): Picture =
      result =
        func (chosen: Option[About]): Pictured =
          for k in 1 .. min(rows, rowsUp) - 1:
            result.lines.add plain("up " & $k & " " & "x".repeat(75))
          let e = chosen.get(stretch(1, 0, -1))
          result.lines.add plain(
            "on " & $int(e.extent.start) & ".." & $int(e.extent.finish)
          )
          result.inSight = chosen.map(columnsOf)

    func about(prefix: string, n: int): Piece =
      piece(
        choosing(n, 0, prefix),
        about = toSeq(1 .. n).mapIt(some(stretch(1, float(5 * it), float(5 * it + 4)))),
      )
    @[
      shown("ride", @[head("ride")] & lines(@[plain("a ride")])),
      shown("profile", @[head("profile"), blocks.drawing(draw)]),
      shown("bests", @[head("bests"), about("b", 12)]),
      shown("efforts", @[head("efforts"), about("c", 12)]),
      shown("zones", @[head("zones"), piece(choosing(12, 0, "z"))]),
    ]

  func seen(v: View, room: Room): seq[string] =
    page(v.showing, v.at, Around(), room, v.cursor)[0 ..^ 2].mapIt(it.text.strip)

  test "a section with a picture stays at the top over those whose rows are about it, then is pushed off by their end":
    let room = room(40, rows = 21)
    var v = opened(laidAs(profiled(4)), Choices(), room)
    let all = v.showing.folded.linesOf.texts
    let (header, next) = (all.find("- profile:"), all.find("- zones:"))
    for top in 0 .. all.len - 21:
      v.at.top = top
      let rows = v.seen(room)
      let under = rows[1 .. ^1].filterIt(it.startsWith("- "))
      if top in header .. next - 6:
        check rows[0] == "- profile:" and rows[1].startsWith("up 1") and
          rows[4].startsWith("on ")
      elif top < header:
        check rows[header - top] == "- profile:"
      elif top >= next:
        check "- profile:" notin rows
      check under.deduplicate == under
      check rows[^1].len == 0 or all[top + 19].startsWith(
        rows[^1].split("›")[0].strip
      ) # (the bottom of the window goes on a line at a time)

  test "the picture shows what the cursor's row is about, in the middle of the window; elsewhere it stays where it was":
    let room = room(40, rows = 21)
    var v = opened(laidAs(profiled(4)), Choices(), room)
    let all = v.showing.folded.linesOf.texts
    proc on(line: string): int =
      for k, l in all:
        if l.startsWith(line):
          return k

    func slid(v: View): int =
      v.at.leftOf(1) # (the profile's section: the second)

    check v.seen(room).anyIt(it == "on 0..-1") and v.slid == 0
    while v.cursor.get.line != on("b10 "):
      v = v.stepped(mvCellDown, room)
    check "- profile:" in v.seen(room)
    check v.slid == (50 + 54 + 1 - 40) div 2 # (32: columns 50 to 54 in the middle)
    v = v.stepped(mvCellUp, room)
    check v.slid == (45 + 49 + 1 - 40) div 2
    let was = v.slid
    check v.stepped(mvCellRight, room).slid == was
    let header = v.stepped(mvHeaderPrevious, room)
    check header.slid == was # (on a header: nothing chosen, and nothing moved)
    let onProfile = header.stepped(mvHeaderPrevious, room)
    check onProfile.cursor.get.line == on("- profile:")
    check onProfile.stepped(mvRight, room).slid == was + sideways
      # (and its own section is moved by hand)
    while v.cursor.get.line != on("b1 "):
      v = v.stepped(mvCellUp, room)
    check v.slid == 0 # (no further than its start)

  test "a picture drawn smaller for what is chosen is moved by its new width; with nothing chosen, its middle stays":
    ## 200 wide, and half that for the second row's extent.
    func draw(columns, rows: int, source: Option[Thing]): Picture =
      result =
        func (chosen: Option[About]): Pictured =
          let half = chosen.isSome and chosen.get.extent.start == 100
          result.lines =
            @[plain("all of it"), plain("x".repeat(if half: 100 else: 200))]
          result.overview = some(
            Overview(
              func (seen: Slice[int]): Line =
                plain($seen.a & "-" & $seen.b)
            )
          )
          if chosen.isSome:
            let c = columnsOf(chosen.get)
            result.inSight = some(
              if half:
                c.a div 2 .. c.b div 2
              else:
                c
            )

    let room = room(40, rows = 21)
    let parts = @[some(stretch(1, 100, 109)), some(stretch(1, 100.5, 109))]
    let ss = @[
      shown("profile", @[head("profile"), blocks.drawing(draw)]),
      shown("bests", @[head("bests"), piece(choosing(2, 0, "b"), about = parts)]),
    ]
    var v = opened(laidAs(ss), Choices(), room)
    func widest(v: View): int =
      v.showing.folded.widest[0]

    while v.showing.folded.chosen.isNone:
      v = v.stepped(mvCellDown, room)
    check v.widest == 100 and v.at.leftOf(0) == (50 + 54 + 1 - 40) div 2
    check "32-71" in v.seen(room) # (its overview says what is in sight)
    let header = v.stepped(mvHeaderPrevious, room)
    check header.showing.folded.chosen.isNone and header.widest == 200
    check abs(header.at.leftOf(0) + 20 - 2 * (v.at.leftOf(0) + 20)) <= 1
      # (its middle, column 52 of 100, now 104 of 200)
    v = v.stepped(mvHeaderNext, room)
    while v.showing.folded.chosen.isNone or
        v.showing.folded.chosen.get.extent.start == 100:
      v = v.stepped(mvCellDown, room)
    check v.widest == 200 and v.at.leftOf(0) == (100 + 109 + 1 - 40) div 2

  test "an overview is a place of the cursor, from which left and right move the picture under it, to its ends":
    func draw(columns, rows: int, source: Option[Thing]): Picture =
      result =
        func (chosen: Option[About]): Pictured =
          Pictured(
            lines: @[plain("all of it"), plain("x".repeat(100)), plain("y")],
            overview: some(
              Overview(
                func (seen: Slice[int]): Line =
                  plain("seen " & $seen.a)
              )
            ),
          )

    let room = room(40, rows = 21)
    let ss = @[
      shown("profile", @[head("profile"), blocks.drawing(draw)]),
      shown("bests", @[head("bests"), piece(choosing(2, 0, "b"))]),
    ]
    var v = opened(laidAs(ss), Choices(), room)
    while v.header != "- profile:":
      v = v.stepped(mvHeaderNext, room)
    let header = v.cursor.get.line
    v = v.stepped(mvCellDown, room)
    check v.cursor.get == (header + 1, 0) and "seen 0" in v.seen(room).join
    for k in 1 .. 12:
      v = v.stepped(mvCellRight, room)
      check v.cursor.get == (header + 1, 0)
      let left = min(k * sideways, v.showing.folded.widest[0] - 40)
      check v.at.leftOf(0) == left
      check ("seen " & $left) in v.seen(room).join
    v = v.stepped(mvCellLeft, room)
    check v.at.leftOf(0) == v.showing.folded.widest[0] - 40 - sideways
    let under = v.stepped(mvCellDown, room)
    check under.cursor.get.line > header + 3 # (over the picture, to the next section)
    check under.stepped(mvCellUp, room).cursor.get.line == header + 1
    check "all of it" in document(title, ss, unbounded).linesOf.texts.join

  test "the picture is drawn to take half the window with its header; where it cannot be, it does not stay":
    for rows in 5 .. 60:
      let room = room(40, rows = rows)
      let v = opened(laidAs(profiled(1000)), Choices(), room)
      let t {.cursor.} = v.showing.folded
      check t.hold.isNone or t.hold.get.lines.len == heldRows(room)
      check t.hold.isSome == (heldRows(room) >= 2)
    check document(title, profiled(50), unbounded).linesOf.texts
      .filterIt(it.startsWith("up ")).len == 49 # (printed: as high as it likes)

  test "folding the profile while it stays leaves the rows under it where they are":
    let room = room(40, rows = 21)
    var v = opened(laidAs(profiled(4)), Choices(), room)
    while v.header != "- profile:":
      v = v.stepped(mvHeaderNext, room)
    for _ in 1 .. 12:
      v = v.stepped(mvLineDown, room) # (the cursor stays on it, as it does)
    check v.header == "- profile:"
    let last = v.seen(room)[^1]
    check v.seen(room)[0] == "- profile:" and last.len > 0
    let folded = v.stepped(mvEnter, room)
    check folded.header == "+ profile:" and folded.seen(room)[0] == "+ profile:"
    check folded.seen(room)[^1] == last
    let again = folded.stepped(mvEnter, room)
    check again.header == "- profile:" and again.seen(room)[^1] == last

  test "a step more or less, the cursor stays on its row, where it was in the window; one no longer shown, to the header":
    let rides = some(Things(subject: "rides", column: 0))
    let walks = some(Things(subject: "walks", column: 0))
    var some3 = choosing(40, 0)
    for k in [10, 20, 30]:
      some3.rows[k - 1].styles = @[styleName"select"]
    let ss = @[
      shown("top", @[head("top")] & lines(@[plain("text")])),
      shown("a", @[head("a"), piece(choosing(30, 0, "q"), walks), piece(some3, rides)]),
    ]
    let room = room(60, rows = 15)
    proc name(v: View): string =
      v.showing.folded.linesOf[v.cursor.get.line].text.strip.split(" ")[0]

    proc row(v: View): int =
      ## Where the cursor is in the window.
      for k, l in page(v.showing, v.at, Around(), room, v.cursor):
        if l.text.strip.startsWith(v.name & " "):
          return k

    var v = opened(laidAs(ss), Choices(), room)
    while v.name != "r20":
      v = v.stepped(mvCellDown, room)
    v = v.stepped(mvCellRight, room)
    let was = v.row
    let more = v.stepped(mvSectionMore, room)
      # (the rows not selected, and the table before)
    check more.name == "r20" and more.cursor.get.column == 1 and more.row == was
    check more.showing.folded.lines.len > v.showing.folded.lines.len + 60
    let less = more.stepped(mvSectionLess, room)
    check less.name == "r20" and less.cursor.get.column == 1
    check v.stepped(mvShowMore, room).name == "r20" # (every section)
    let other = more.stepped(mvCellDown, room)
    check other.name == "r21"
    check other.stepped(mvSectionLess, room).header == "- a:" # (not selected)
    check v.stepped(mvSectionLess, room).header == "+ a:" # (folded)

  test "a section writes no blank line":
    expect AssertionDefect:
      discard piece(plain(""))

  test "without colour, its lines of text start where its tables' rows do; folded, a header's mark is after that":
    let ss = @[shown("a", @[head("a", "12")] & lines(@[plain("text")]) & table("r", 1))]
    let d = document(title, ss, room(60, dwPlain))
    check d.linesOf[1 ..^ 1].mapIt(it.plainText) ==
      @["", "  a: 12", "  text", "", "  name    n", "  r1      1"]
    check d.folded(Choices(folds: {"a": fdFolded}.toTable), room(unbounded)).linesOf[
      1 ..^ 1
    ].mapIt(it.plainText) == @["", "  + a: 12"]
    check document(title, ss, 60).linesOf[2].text == "a: 12" # (in colour, as it is)

  test "a section says its headlines: folded, they are what it shows, marked before its name, whatever is in em":
    let ss = @[
      shown(
        "a",
        @[headline("a", ~"<em 12> km")] & lines(@[~"<em not> a headline"]) &
          @[head("b", "2")],
      )
    ]
    check document(title, ss, 40)
      .folded(Choices(folds: {"a": fdFolded}.toTable), room(40)).linesOf.texts[1 ..^ 1] ==
      @["", "+ a: 12 km", "b: 2"]

  test "a section with nothing to show is left out":
    check document(title, @[shown("a", @[])], 40).len == 1 # (the title alone)

  test "a table is unlined, its numbers to the right, its gaps a spring (`window.tableOf`); nothing wrapped":
    let ss = @[
      shown(
        "a", @[piece(grid(@["name", "km"], @[row(@["a", "5.5"]), row(@["b", "12.0"])]))]
      )
    ]
    check document(title, ss, unbounded).linesOf.texts[2 .. 4] ==
      @["name    km", "a      5.5", "b     12.0"] # (as printed)
    check document(title, ss, 14).linesOf.texts[3 .. 4] ==
      @["a        5.5", "b       12.0"]
    check document(title, ss, 9).linesOf.texts[3 .. 4] == @["a     5.5", "b    12.0"]
    let three =
      @[shown("a", @[piece(grid(@["a", "b", "c"], @[row(@["x", "1", "2"])]))])]
    check document(title, three, 40).linesOf.texts[2 .. 3] ==
      @["a    b    c", "x    1    2"]
    let xs = "x".repeat(60)
    let long = @[shown("a", @[piece(grid(@["name", "from"], @[row(@["a", xs])]))])]
    check document(title, long, 20).linesOf[3].width == 65 # (not wrapped to the room)

  test "a table's headings and first column are known to the window, so that they stay":
    let d = document(title, @[shown("a", @[head("a")] & table("r", 2))], unbounded)
    check d.heading == @[none(int), none(int), none(int), some(3), some(3), some(3)]
    check d.frozen[4] == "name  ".len # (the first column and its gap)

  test "a line is widened to the room where it says, in fill, the title too; printed (boundless), nothing is":
    let t = ~"<em title><fill><hide x>"
    let ss = @[shown("a", lines(@[~"a<fill>b"]))]
    check document(t, ss, 12).linesOf.texts == @["title      x", "", "a          b"]
    check document(t, ss, room(12).boundless).whole.texts == @["title x", "", "a b"]

suite "summary: a section's three states, in the window":
  test "some of its rows selected, a section opens on them (-); Enter shows all (=), folds it (+), and so on":
    let laid = laidAs(@[shown("a", @[head("a", "3")] & piece(choosing(3, 1)))])
    var v = opened(laid, Choices(), (60, 20))
    check v.header == "- a: 3" and v.shownRows == @["r1"]
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "= a: 3" and v.shownRows == @["r1", "r2", "r3"]
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "+ a: 3" and v.shownRows.len == 0
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "- a: 3" and v.shownRows == @["r1"]

  test "opened from a thing, the cursor is at the start of its row, its section shown a step more if the row was not shown":
    let rides = piece(choosing(30, 2), some(Things(subject: "rides", column: 1)))
    let laid = laidAs(@[shown("a", @[head("a", "30")] & rides)])
    let selected = openedOn(laid, Choices(), Thing(subject: "rides", id: 20), (60, 10))
    check selected.header.splitWhitespace ==
      @["r2", "2"] # (selected: shown as it was, `-`)
    check selected.cursor.get.column == 0 and selected.at.leftOf(0) == 0
      # (at the start of the row, not on the cell that names it: the window not moved sideways)
    check selected.showing.choices.folds.len == 0
    let other = openedOn(laid, Choices(), Thing(subject: "rides", id: 250), (60, 10))
    check other.header.splitWhitespace == @["r25", "25"]
    check other.showing.choices.folds["a"] == fdAll # (not selected: all, `=`)
    check other.at.top > 0 # (the window moved to show it)
    var folded = Choices()
    folded.folds["a"] = fdFolded
    check openedOn(laid, folded, Thing(subject: "rides", id: 10), (60, 10)).showing.choices.folds[
      "a"
    ] == fdSelected # (folded: a step more is enough)
    check openedOn(laid, Choices(), Thing(subject: "climbs", id: 10), (60, 10)).cursor ==
      opened(laid, Choices(), (60, 10)).cursor # (no row of it: as opened)

  test "all its rows selected, a section still has `-`: it says what Enter on a name there opens":
    let laid = laidAs(@[shown("a", @[head("a", "2")] & piece(choosing(2, 2)))])
    var v = opened(laid, Choices(), (60, 20))
    check v.header == "- a: 2" and v.shownRows == @["r1", "r2"]
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "= a: 2" and v.shownRows == @["r1", "r2"]

  test "a table of things that a selection does not hold is shown whole, and each opens among them all":
    let it = shown(
      "bests",
      @[
        piece(
          grid(@["target"], @[row(@[plain("10km")], id = some(7'i64))]),
          some(Things(subject: "bests", column: 0, all: true)),
        )
      ],
    )
    var v = opened(laidAs(@[it]), Choices(), (60, 20))
    check v.showing.folded.sections.allIt(not it.selectable)
    let line = toSeq(0 ..< v.showing.folded.lines.len).filterIt(
        v.showing.folded.thingOf(it).isSome
      )
    check line.len == 1
    v.cursor = some((line[0], 0))
    check v.opening == some(Opening(thing: Thing(subject: "bests", id: 7), all: true))

  test "none of its rows selected, a table of things shows none (-); a table of no things cannot be selected: `+` and `-`, no `=`":
    let things = shown(
      "a",
      @[head("a", "2")] &
        piece(choosing(2, 0), some(Things(subject: "climbs", column: 0))),
    )
    let v = opened(laidAs(@[things]), Choices(), (60, 20))
    check v.header == "- a: 2" and v.shownRows.len == 0
    check v.stepped(mvEnter, (60, 20)).shownRows == @["r1", "r2"]
    let plainRows = laidAs(@[shown("a", @[head("a", "2")] & piece(choosing(2, 0)))])
    var w = opened(plainRows, Choices(), (60, 20))
    check w.header == "- a: 2" and w.shownRows == @["r1", "r2"] # (shown: all of it)
    w = w.stepped(mvEnter, (60, 20))
    check w.header == "+ a: 2"
    check w.stepped(mvEnter, (60, 20)).header == "- a: 2"
    let all = opened(plainRows, Choices(all: true), (60, 20))
    check all.header == "- a: 2" and
      all.stepped(mvSectionMore, (60, 20)).header == "- a: 2"
      # (in the text of `--all` too; and no step past it)

  test "what a picture has behind it is what the section that lists such things shows: none (+), the selected (-), any (=)":
    let rides = shown(
      "rides",
      @[head("rides", "3")] &
        piece(choosing(3, 2), some(Things(subject: "activities", column: 0))),
    )
    var v = opened(laidAs(@[rides]), Choices(), (60, 20))
    check v.header == "- rides: 3" and v.listed("activities") == some(@[10'i64, 20'i64])
    check v.listed("climbs").isNone # (it lists none)
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "= rides: 3" and v.listed("activities").isNone
    v = v.stepped(mvEnter, (60, 20))
    check v.header == "+ rides: 3" and v.listed("activities") == some(newSeq[int64]())

  test "the rest of a header's line is a place of the cursor, after its mark, name and colon; Enter there folds nothing":
    let zones = shown("zones", @[head("zones", "1h15m", "highest 158bpm")])
    let v = opened(laidAs(@[zones]), Choices(), (60, 20))
    check v.header == "- zones: 1h15m highest 158bpm"
    let places = v.showing.folded.placesOf(room(60))[v.cursor.get.line]
    check places.len == 2 and places[0].first == 0 and places[1].first == "- zones: ".len
      # (the name and the colon one place; what follows the other)
    let along = v.stepped(mvCellRight, (60, 20))
    check along.cursor.get.column == 1
    check along.stepped(mvEnter, (60, 20)).showing.choices.folds.len == 0
      # (on the text: nothing folded)
    check v.stepped(mvEnter, (60, 20)).header.startsWith("+ zones")
      # (on its name: folded)

  test "scrolled sideways, each headline's title stays and what follows it moves":
    let long = "x".repeat(50) & "end"
    let ride = shown("ride", @[head("ride", "20.0km"), head("tags", "", long)])
    var v = opened(laidAs(@[ride]), Choices(), (30, 20))
    let t {.cursor.} = v.showing.folded
    let k = t.linesOf.texts.find("tags: " & long)
    check t.frozen(k) == "tags: ".len and t.frozen(k - 1) == "- ride: ".len
    for _ in 1 .. 10:
      v = v.stepped(mvRight, (30, 20))
    let seen = pages
      .page(v.showing, v.at, Around(), (30, 20))
      .mapIt(it.spans.text)
      .filterIt(it.startsWith("tags: "))
    check seen.len == 1 and "end" in seen[0]

  test "every headline of a section has its title and what follows as two places, not only the header":
    let ride =
      shown("ride", @[head("ride", "20.0km", "20.0kmh"), head("tags", "2", "a b")])
    let v = opened(laidAs(@[ride]), Choices(), (60, 20))
    let t {.cursor.} = v.showing.folded
    let tags = t.linesOf.texts.find("tags: 2 a b")
    check tags > 0
    let places = t.placesOf(room(60))[tags]
    check places.len == 2 and places[0].first == 0 and places[0].last == "tags:".len and
      places[1].first == "tags: ".len

  test "a headline's items are places of their own, and one that jumps is what Enter opens":
    let jump = Jump(thing: Thing(subject: "activities", id: 7), all: true)
    let ride = shown(
      "ride",
      @[
        head("ride", "20.0km"),
        headline(
          "tags", @[Item(line: plain("x"), jump: some(jump)), Item(line: plain("y"))]
        ),
      ],
    )
    var v = opened(laidAs(@[ride]), Choices(), (60, 20))
    let t {.cursor.} = v.showing.folded
    let k = t.linesOf.texts.find("tags: x y")
    check t.placesOf(room(60))[k].mapIt(it.first) == @[0, "tags: ".len, "tags: x ".len]
    v.cursor = some((k, 1))
    check v.opening.get.thing == jump.thing and v.opening.get.all
    v.cursor = some((k, 2))
    check v.opening.isNone # (an item that opens nothing)
    v.cursor = some((k, 0))
    check v.opening.isNone # (the title opens nothing)

  test "folded, a section's tables are not there: the window does not scroll to see them":
    var wide = choosing(1, 0)
    wide.rows[0].cells[0] = plain("x".repeat(100))
    let laid = laidAs(@[shown("a", @[head("a", "1")] & piece(wide))])
    let folded = Choices(folds: {"a": fdFolded}.toTable)
    check opened(laid, folded, (60, 20)).stepped(mvRight, (60, 20)).at.leftOf(0) == 0
    check opened(laid, Choices(), (60, 20)).stepped(mvRight, (60, 20)).at.leftOf(0) > 0

  test "in the summary of `--all`, a section opens on all its rows":
    let laid = laidAs(@[shown("a", @[head("a", "3")] & piece(choosing(3, 1)))])
    let v = opened(laid, Choices(all: true), (60, 20))
    check v.header == "= a: 3" and v.shownRows == @["r1", "r2", "r3"]
    check v.stepped(mvEnter, (60, 20)).stepped(mvEnter, (60, 20)).header == "- a: 3"

  test "showing the selected, a table with none of them is left out, headings and all":
    let laid = laidAs(
      @[
        shown(
          "a", @[head("a", "4")] & piece(choosing(2, 1)) & piece(choosing(2, 0, "q"))
        )
      ]
    )
    let v = opened(laid, Choices(), (60, 20))
    check v.shownRows == @["r1"]
    check v.showing.folded.linesOf.texts.countIt(it.strip.startsWith("name")) == 1
    check v.stepped(mvEnter, (60, 20)).shownRows == @["r1", "r2", "q1", "q2"]

  test "+ shows every section a step more, - a step less; the states are kept by name for the next text":
    let ss = @[
      shown("a", @[head("a", "3")] & piece(choosing(3, 1))),
      shown("b", @[head("b", "1")] & piece(choosing(1, 1))),
    ]
    var v = opened(laidAs(ss), Choices(), (60, 30)).stepped(mvShowMore, (60, 30))
    check v.shownRows == @["r1", "r2", "r3", "r1"]
    check opened(laidAs(ss), v.showing.choices, (60, 30)).shownRows == v.shownRows
    check v.stepped(mvShowMore, (60, 30)).shownRows == v.shownRows # (all: no more)
    v = v.stepped(mvShowLess, (60, 30)) # (the selected)
    check v.shownRows == @["r1", "r1"]
    v = v.stepped(mvShowLess, (60, 30)) # (folded)
    check v.shownRows.len == 0 and
      v.showing.folded.linesOf.texts[1 ..^ 1].filterIt(it.len > 0) ==
      @["+ a: 3", "+ b: 1"]
    check v.stepped(mvShowMore, (60, 30)).shownRows == @["r1", "r1"] # (a step at a time)

  test "a table's rows know their things, the selected alone too":
    var picked = choosing(3, 1)
    picked.rows[2].styles = @[styleName"select"]
    let pieces =
      @[head("a", "3")] & piece(picked, some(Things(subject: "climbs", column: 0)))
    func things(v: View): seq[int64] =
      v.showing.folded.things.filterIt(it.isSome).mapIt(it.get.id)

    var v = opened(laidAs(@[Shown(name: "a", pieces: pieces)]), Choices(), (60, 20))
    check v.shownRows == @["r1", "r3"] and v.things == @[10'i64, 30]
    check v.stepped(mvEnter, (60, 20)).things == @[10'i64, 20, 30]

suite "summary: a table sorted in the window":
  func sortable(selected: int): Shown =
    ## A section "a" of a table of three climbs, r1 r2 r3, the first `selected` selected, its `n` sorting: r3 r1 r2
    ## the better first, r2 r1 r3 the worse.
    let sorts = @[
      ColumnSort(
        heading: SortColumn(column: 1, key: none(string)),
        orders: some(Orders(better: @[2, 0, 1], worse: @[1, 0, 2])),
      )
    ]
    shown(
      "a",
      @[piece(choosing(3, selected), some(Things(subject: "climbs", column: 0)), sorts)],
    )

  func laid(s: Shown, sorted: seq[(string, Sorted)], selected = false): Laid =
    let choices = Choices(
      sorted: sorted.toTable,
      folds: (if selected: {"a": fdSelected}.toTable else: {"a": fdAll}.toTable),
    )
    layout.document(plain("title"), @[s], 40, choices)

  test "in its own order until one is chosen; then its rows, and their things, in that order, the heading marked":
    let own = laid(sortable(0), @[])
    check own.linesOf.texts.filterIt(it.startsWith("r")).mapIt(it[0 .. 1]) ==
      @["r1", "r2", "r3"]
    let better = laid(sortable(0), @[("a/climbs", (column: 1, reversed: false))])
    check better.linesOf.texts.filterIt(it.startsWith("r")).mapIt(it[0 .. 1]) ==
      @["r3", "r1", "r2"]
    check better.unfolded.things.filterIt(it.isSome).mapIt(it.get.id) ==
      @[30'i64, 10, 20]
    check better.linesOf.texts.filterIt(it.startsWith("name")) ==
      own.linesOf.texts.filterIt(it.startsWith("name"))
      # (no arrow: the window marks it, `sorted`)
    let worse = laid(sortable(0), @[("a/climbs", (column: 1, reversed: true))])
    check worse.linesOf.texts.filterIt(it.startsWith("r")).mapIt(it[0 .. 1]) ==
      @["r2", "r1", "r3"]

  test "showing its selected, they are in the order chosen too; the table says what its headings sort, by its name":
    let shown =
      laid(sortable(2), @[("a/climbs", (column: 1, reversed: false))], selected = true)
    check shown.linesOf.texts.filterIt(it.startsWith("r")).mapIt(it[0 .. 1]) ==
      @["r1", "r2"]
    let sorts = shown.unfolded.tables[0].at.sorts.get
    check sorts.name == "a/climbs" and sorts.columns.mapIt(it.column) == @[1]

  test "sorted by a column with no values at all (no effort in the last twelve months), the rows stay as they are":
    var s = sortable(0)
    s.pieces[0].sorts[0].orders = some(Orders(better: @[], worse: @[]))
    for reversed in [false, true]:
      let l = laid(s, @[("a/climbs", (column: 1, reversed: reversed))])
      check l.linesOf.texts.filterIt(it.startsWith("r")).mapIt(it[0 .. 1]) ==
        @["r1", "r2", "r3"]

  test "sorted, the cursor stays on its row, even beside a row alike":
    let sorts = @[
      ColumnSort(
        heading: SortColumn(column: 1, key: none(string)),
        orders: some(Orders(better: @[2, 0, 1], worse: @[1, 0, 2])),
      )
    ]
    var g =
      grid(@["name", "n"], @[row(@["x", "1"]), row(@["x", "1"]), row(@["y", "2"])])
    for k in 0 .. 2:
      g.rows[k].id = some(int64(k))
    let s = shown("a", @[piece(g, some(Things(subject: "climbs", column: 0)), sorts)])
    func laidAs(s: Shown): LaidAs =
      result = proc(room: Room, choices: Choices): Laid =
        layout.document(plain("title"), @[s], room, choices)

    var v = opened(laidAs(s), Choices(all: true), (40, 20))
    let rows = toSeq(0 ..< v.showing.folded.lines.len).filterIt(
        v.showing.folded.lines[it].row >= 0
      )
    v.cursor = some((rows[1], 1)) # (the second `x 1`)
    v = v.stepped(mvEnter, (40, 20)) # (y, then the first x, then the second)
    check v.showing.folded.lines[v.cursor.get.line].row == 2
    check v.showing.folded.keyOf(v.cursor.get.line) == some(1)

  test "two tables that sort, of one subject, in one section are a bug: they would share an order":
    let sorts = @[
      ColumnSort(
        heading: SortColumn(column: 1, key: none(string)),
        orders: some(Orders(better: @[0], worse: @[0])),
      )
    ]
    var g = grid(@["name", "n"], @[row(@["x", "1"])])
    g.rows[0].id = some(1'i64)
    let climbs = piece(g, some(Things(subject: "climbs", column: 0)), sorts)
    discard
      layout.document(plain("title"), @[shown("a", @[climbs])], room(40), Choices())
    expect AssertionDefect:
      discard layout.document(
        plain("title"), @[shown("a", @[climbs, climbs])], room(40), Choices()
      )

suite "summary: the thing a summary was opened from":
  test "its rows are in `source` (every one, as a ride climbing twice has two); of another subject, none is":
    var rides = choosing(3, 0)
    for r, id in [7'i64, 8, 7]:
      rides.rows[r].id = some(id)
    let marked =
      shown("a", @[piece(rides, some(Things(subject: "activities", column: 0)))])
    func sourced(l: Laid): seq[bool] =
      l.unfolded.lines.filterIt(it.table.isSome and it.row >= 0).mapIt(
        it.line.anyIt(styleName"source" in it.styles)
      )

    let all = Choices(folds: {"a": fdAll}.toTable)
    check layout.document(
      plain("t"), @[marked], 40, all, some(Thing(subject: "activities", id: 7))
    ).sourced == @[true, false, true]
    check layout.document(
      plain("t"), @[marked], 40, all, some(Thing(subject: "climbs", id: 7))
    ).sourced == @[false, false, false]
    check layout.document(plain("t"), @[marked], 40, all).sourced ==
      @[false, false, false]
