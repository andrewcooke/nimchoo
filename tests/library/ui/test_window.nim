import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[keys, line, markup]
import nimchoo/pkg/library/ui/[screen, window]
import ../../support/rooms

func numbered(n: int): seq[Line] =
  ## A text of `n` lines, "line 1" ...
  for k in 1 .. n:
    result.add plain("line " & $k)

suite "window: the keys":
  test "the arrows and j k move a line; space, PgDn, PgUp and b a page; Home, End, g and G to the ends":
    check moveOf(Key(kind: kkUp)) == mvLineUp
    check moveOf(Key(kind: kkChar, c: 'j')) == mvLineDown
    check moveOf(Key(kind: kkChar, c: ' ')) == mvPageDown
    check moveOf(Key(kind: kkPageUp)) == mvPageUp
    check moveOf(Key(kind: kkChar, c: 'b')) == mvPageUp
    check moveOf(Key(kind: kkHome)) == mvTop
    check moveOf(Key(kind: kkChar, c: 'G')) == mvEnd

  test "q, Ctrl-C and the end of the input quit; ? shows the keys; anything else, a resize too, stays":
    check moveOf(Key(kind: kkChar, c: 'q')) == mvQuit
    check moveOf(Key(kind: kkChar, c: '\x03')) == mvQuit
    check moveOf(Key(kind: kkEnded)) == mvQuit
    check moveOf(Key(kind: kkChar, c: '?')) == mvKeys
    check moveOf(Key(kind: kkInterrupted)) == mvStay
    check moveOf(Key(kind: kkOther)) == mvStay
    check moveOf(Key(kind: kkChar, c: 'x')) == mvStay

suite "window: where it may be":
  test "a move is held to the text: never before its start, never so far that the window shows less than it could":
    check moved(0, mvLineUp, 100, 20) == 0
    check moved(0, mvLineDown, 100, 20) == 1
    check moved(0, mvPageDown, 100, 20) == 20
    check moved(75, mvPageDown, 100, 20) == 80
    check moved(10, mvPageUp, 100, 20) == 0
    check moved(30, mvTop, 100, 20) == 0
    check moved(0, mvEnd, 100, 20) == 80
    check moved(0, mvEnd, 10, 20) == 0 # (a text shorter than the window)
    check moved(90, mvStay, 100, 20) == 80 # (the window made taller)

  test "the status line takes the last row":
    check rowsOf(24) == 23
    check rowsOf(1) == 1

suite "window: what fits is printed":
  test "a text fits when it, its last line and the prompt are as high as the window at most, and none is wider":
    let last = some(plain("done: 3 of 3 activities"))
    check fits(numbered(21), last, 80, 23)
    check not fits(numbered(22), last, 80, 23)
    check fits(numbered(22), none(Line), 80, 23)
    check not fits(@[plain("x".repeat(81))], last, 80, 23)

suite "window: the page":
  test "the page is as high as the window: the lines from the window's first, blank rows after the end, the status line":
    let p = page(numbered(30), 5, none(Line), 40, 10, keys = false)
    check p.len == 10
    check p[0].text == "line 6" and p[8].text == "line 14"
    let short = page(numbered(3), 0, none(Line), 40, 10, keys = false)
    check short.len == 10 and short[3].len == 0 and short[8].len == 0

  test "the status line: the lines shown of how many, arrows where there is more, the last line, and ? keys at the right, as wide as the window":
    let last = some(~"done: <select 30> of 1,121 activities")
    let s = page(numbered(30), 5, last, 70, 10, keys = false)[^1]
    check s.text.startsWith("6–14 of 30 ↑ ↓ · done: 30 of 1,121 activities")
    check s.text.endsWith("? keys")
    check s.width == 70
    check page(numbered(30), 0, last, 70, 10, keys = false)[^1].text.startsWith(
      "1–9 of 30 ↓ ·"
    )
    check page(numbered(30), 21, last, 70, 10, keys = false)[^1].text.startsWith(
      "22–30 of 30 ↑ ·"
    )

  test "a status line wider than the window is cut to it; so are the lines":
    let p = page(@[plain("x".repeat(50))], 0, some(plain("y".repeat(60))), 30, 5, false)
    check p.allIt(it.width <= 30)

  test "? shows the keys in place of the status line":
    let p = page(numbered(30), 0, none(Line), 200, 10, keys = true)
    check p[^1].text == keysLine.text

suite "screen: a page drawn over the screen":
  test "from the top-left, each line cleared to its end, the rows below cleared, and no new line after the last":
    check frameOf(@["a", "b"]) == "\e[H" & "a\e[K\nb\e[K" & "\e[J"
    check "\e[2J" notin frameOf(@["a"])
      # (never the whole screen: some terminals keep it)
