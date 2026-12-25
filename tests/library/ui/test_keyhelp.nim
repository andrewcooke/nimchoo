import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[columns, keys, line]
import nimchoo/pkg/library/ui/[keyhelp, window]
import ../../support/rooms

const
  every = Help(paging: true, folding: true, opening: true, sorting: true, back: true)
  bare = Help()

func textOf(h: Help): string =
  h.helpLines(room(200)).mapIt(it.text).join("\n")

func pageOf(columns, rows: int, text = "x"): seq[Drawn] =
  for k in 1 .. rows:
    result.add plain(text.repeat(columns div text.columns)).asDrawn(dwColour)

suite "keyhelp: the keys that ? shows":
  test "every key that does something is there, and those that do nothing here are not":
    for c in ' ' .. '~':
      if moveOf(Key(kind: kkChar, c: c)) notin {mvStay, mvKeys} and c != 'Q':
        let name = (if c == ' ': "space" else: $c)
        check name in every.textOf.replace(",", " ").splitWhitespace
    check "Shift" notin bare.textOf
    check "Tab" notin bare.textOf
    check "Enter" notin bare.textOf
    check "q Esc" in bare.textOf # (the first text: Esc quits)
    check "Esc ⌫" in every.textOf
    check "sort" notin Help(folding: true, opening: true).textOf

  test "the keys of the text's own are there too":
    var h = every
    h.own = @[('M', "a map of it")]
    check h.textOf.splitLines.anyIt("M " in it and "a map of it" in it)

  test "how to move a picture from its overview is there only with one":
    var h = every
    check "sparkline" notin h.textOf
    h.overview = true
    check "sparkline" in h.textOf

  test "with a search, n and p are the matches'":
    var h = every
    h.searching = true
    check "n p, Shift" in every.textOf
    check "n p, Shift" notin h.textOf
    check h.textOf.splitLines.anyIt("n p" in it and "match" in it)
    check h.textOf.splitLines.anyIt("Esc" in it and "end the search" in it)

suite "keyhelp: the box over the page":
  test "the page is in sight round it, as wide as it was, the status line under it":
    let page = pageOf(100, 24)
    let shown = page.helped(every, 0, (100, 24))
    check shown.len == 24
    check shown.allIt(it.width == 100)
    check shown[^1].text == page[^1].text
    check shown[0].text == page[0].text
    let boxed = shown.filterIt("│" in it.text)
    check boxed.len == every.helpLines(room(100)).len # (all of it, in 24 rows)
    check boxed.allIt(it.text.startsWith("xxx") and it.text.endsWith("xxx"))

  test "it lines up over short lines and wide characters":
    for text in ["", "漢"]:
      let page = pageOf(100, 24, (if text.len > 0: text else: " ")).mapIt(
          if text.len > 0:
            it
          else:
            plain("").asDrawn(dwColour)
        )
      let shown = page.helped(every, 0, (100, 24))
      let edges = shown.filterIt("│" in it.text).mapIt(
          it.text[0 ..< it.text.find("│")].columns
        )
      check edges.deduplicate.len == 1

  test "in a low window it scrolls, saying where there is more; other keys close it, as any does when all is shown":
    let low: Room = (100, 10)
    let n = every.helpLines(low).len
    check "keys ↓" in pageOf(100, 10).helped(every, 0, low).mapIt(it.text).join
    check helpMoved(0, 1, every, low) == some(1)
    check helpMoved(0, -1, every, low) == some(0)
    let last = helpMoved(0, 1000, every, low).get
    let shown = pageOf(100, 10).helped(every, last, low).mapIt(it.text)
    check "keys ↑ ─" in shown.join
    check "quit" in shown.join
    check last < n
    check helpMoved(1, 0, every, low).isNone
    check helpMoved(0, 1, every, (100, 24)).isNone

  test "a window too narrow or too low for it is still a page of its size":
    for size in [(20, 5), (5, 3), (1, 1), (60, 2)]:
      let shown = pageOf(size[0], size[1]).helped(every, 0, size)
      check shown.len == size[1]
      if size[0] > 5:
        check shown.allIt(it.width <= size[0])
