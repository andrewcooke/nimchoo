import std/[unicode, unittest]
import nimchoo/core/columns

suite "columns: how wide text is in a terminal":
  test "most characters take one column, accented letters and subscripts too":
    check columns("abc") == 3
    check columns("Farellones₃") == 11
    check columns("Ñuñoa") == 5

  test "CJK, Hangul, fullwidth forms and emoji take two":
    check columns("北京") == 4
    check columns("서울") == 4
    check columns("ＡＢ") == 4
    check columns("🚲") == 2
    check columns("a北b") == 4

  test "combining marks, joiners, variation selectors and control characters take none":
    check columns("é") == 1 # (e and a combining acute)
    check columns("a‍b") == 2
    check columns("❤️") == 1
    check columns("a\tb") == 2

  test "the characters of ambiguous width take one":
    check columns("·…│█▸") == 5

  test "the start of a text that fits a number of columns: a wide character that would cross the edge is left out":
    check firstColumns("abcdef", 3) == "abc"
    check firstColumns("北京市", 3) == "北"
    check firstColumns("北京市", 4) == "北京"
    check firstColumns("éx", 1) == "é"
    check firstColumns("abc", 10) == "abc"
    check firstColumns("abc", 0) == ""

  test "every character of the ranges is counted as its range says":
    # (the ranges are sorted and apart: a character on either edge of one is found)
    for (c, w) in [
      (0x1100, 2),
      (0x115F, 2),
      (0x1160, 1),
      (0x0300, 0),
      (0x036F, 0),
      (0x0370, 1),
      (0x302A, 0),
      (0x302E, 2),
      (0x3029, 2),
      (0xAC00, 2),
      (0xD7A3, 2),
      (0xD7A4, 1),
      (0x1F3FB, 0),
      (0x1F3FA, 2),
      (0x3FFFD, 2),
      (0xE0100, 0),
    ]:
      check columns(Rune(c)) == w
