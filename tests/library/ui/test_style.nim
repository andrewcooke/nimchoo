import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[line, markup, theme]
import nimchoo/pkg/library/ui/style
import ../../support/sources

suite "ui style: rendering":
  let paint = Paint(
    theme: parseTheme("good fg=green\nbad fg=red\nem weight=bold\nhide fg=#585858"),
    painting: pnColour,
  )

  test "without colour it is just the text":
    var plainPaint = paint
    plainPaint.painting = pnPlain
    check render(@[span("a", "bad", "em"), span("b")], plainPaint) == "ab"

  test "with colour, styled spans get their codes and a reset":
    check render(@[span("go", "good")], paint) == "\e[32mgo\e[0m"
    check render(@[span("no", "bad", "em")], paint) == "\e[1;31mno\e[0m"
    check render(@[span("sh", "hide")], paint) == "\e[38;2;88;88;88msh\e[0m"

  test "plain spans get no codes, unless the base gives them a look":
    check render(@[span("a"), span("b", "warn"), span("c")], paint) == "abc"
      # (this theme has no warn)
    let dark = Paint(theme: parseTheme("fg=white"), painting: pnColour)
    check render(@[span("a")], dark) == "\e[37ma\e[0m"

  test "a style the theme lacks changes nothing":
    let t = parseTheme("fg=white\nem weight=bold")
    check lookOf(t, @[anyStyle("nosuch")]) == lookOf(t, @[])
    check lookOf(t, @[styleName"em"]).weight == wtBold

  test "the built-in themes are themes, each with a rule for every style the program uses":
    for t in builtInThemes:
      let theme = parseTheme(t.text)
      for n in programStyles:
        checkpoint t.name & ": " & n
        check theme.rules.anyIt(it.names == @[n] and it.at.isNone)

  test "the documentation of the package says what each style is for":
    let doc = readFile(repository / "src/nimchoo/pkg/library/ui/package.nim")
    let entries = doc.splitLines
      .filterIt(it.startsWith("## * `") or it.startsWith("##   `"))
      .join(" ")
    for n in programStyles:
      checkpoint n
      check "`" & n & "`" in entries

  test "in the built-in themes a rule with alt differs from the same without it, as drawn":
    for t in builtInThemes:
      let theme = parseTheme(t.text)
      for r in theme.rules:
        if altStyle in r.names and r.names.len > 1:
          let others = r.names.filterIt(it != altStyle)
          checkpoint t.name & ": " & r.selector
          check lookOf(theme, r.names.mapIt(anyStyle(it))) !=
            lookOf(theme, others.mapIt(anyStyle(it)))

  test "in the built-in themes a number in the colour of a gradient's dots is fainter than they are, its unit too":
    for t in builtInThemes:
      let theme = parseTheme(t.text)
      func contrast(c, bg: Colour): int =
        abs(int(c.r) - int(bg.r)) + abs(int(c.g) - int(bg.g)) + abs(
          int(c.b) - int(bg.b)
        )

      for k in ["0.00", "0.25", "0.50", "0.60", "1.00"]:
        let dots = lookOf(theme, @[anyStyle("gradient"), anyStyle(k)])
        for unit in [newSeq[StyleName](), @[styleName"unit"]]:
          let number =
            lookOf(theme, @[anyStyle("gradient"), anyStyle(k), styleName"key"] & unit)
          checkpoint t.name & " " & k
          check number.bg == dots.bg
          check contrast(number.fg, dots.bg) < contrast(dots.fg, dots.bg)

suite "ui style: rendering looks that run on":
  test "spans side by side that look the same share their codes":
    let p = Paint(theme: parseTheme("select fg=blue"), painting: pnColour)
    check render(@[span("a", "select"), span(" ", "select"), span("b", "select")], p) ==
      "\e[34ma b\e[0m"
    check render(@[span("a", "select"), span(" "), span("b", "select")], p) ==
      "\e[34ma\e[0m \e[34mb\e[0m"

suite "ui style: literal text":
  test "a code span is in the typed style, over the span's own; a backtick in a value is drawn as it is":
    let p = Paint(theme: parseTheme("code fg=blue\nem weight=bold"), painting: pnColour)
    check render(@[span("run "), span("nch db", "code")], p) == "run \e[34mnch db\e[0m"
    check render(@[span("x", "em", "code")], p) == "\e[1;34mx\e[0m"
    check render(@[span("a name with `ticks`")], p) == "a name with `ticks`"
    let name = "a`b"
    check render(~"the activity `{name}`", p) == "the activity \e[34ma`b\e[0m"

suite "ui style: messages are one colour":
  test "in a warning or a failure what is between backticks is drawn as it is, in the message's style":
    let p = Paint(
      theme: parseTheme("code fg=blue\nwarn fg=red\nbad fg=red"), painting: pnColour
    )
    check render(@[span("use `nch db`", "warn")], p) == "\e[31muse `nch db`\e[0m"
    check render(@[span("use `nch db`", "alt", "bad")], p) == "\e[31muse `nch db`\e[0m"
    check render(@[span("use "), span("nch db", "code")], p) == "use \e[34mnch db\e[0m"
      # (elsewhere, code)
