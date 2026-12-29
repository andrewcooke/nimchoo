import std/[options, sequtils, sets, strutils, unittest]
import nimchoo/core/[errors, line, markup, theme]
import nimchoo/pkg/library/ui/style

proc problem(text: string): string =
  try:
    discard parseTheme(text)
    "no error"
  except ThemeError as e:
    e.msg

func rgb(r, g, b: uint8): Colour =
  Colour(kind: ckRgb, r: r, g: g, b: b)

func look(t: Theme, names: varargs[string]): Look =
  lookOf(t, names.mapIt(anyStyle(it)))

func ties(t: Theme, names: varargs[string]): seq[Tie] =
  looked(t, names.mapIt(anyStyle(it))).ties

func fgOf(t: Theme, name: string): Colour =
  t.given(name).fg.get.colour

suite "ui theme: reading a theme file":
  test "a rule gives only the properties it names":
    let t =
      parseTheme("# a comment\n\njump  underline=yes\nem fg=#ff8000 weight=bold\n")
    check t.given("jump").underline == some(true)
    check t.given("jump").fg.isNone
    check t.given("jump").weight.isNone
    check t.given("em").fg == some(fixed(rgb(255, 128, 0)))
    check t.given("em").weight == some(wtBold)

  test "the rules keep the order of the file; a selector's names are in any order":
    let t = parseTheme("k\na\nc+a fg=red\n")
    check t.rules.mapIt(it.selector) == @["k", "a", "c+a"]
    check t.given("a+c").fg == some(fixed(Colour(kind: ckBasic, index: 1)))

  test "the line with no name is the base":
    let t = parseTheme("fg=#808080 weight=bold\nem fg=#ffffff")
    check t.given("").fg == some(fixed(rgb(128, 128, 128)))
    check lookOf(t, @[]).weight == wtBold

  test "colours are terminal, one of the sixteen, or #rrggbb":
    let t = parseTheme("x fg=terminal bg=bright-blue\ny fg=red bg=#000000")
    check t.given("x").fg == some(fixed(Colour(kind: ckTerminal)))
    check t.given("x").bg == some(fixed(Colour(kind: ckBasic, index: 12)))
    check t.given("y").fg == some(fixed(Colour(kind: ckBasic, index: 1)))
    check t.given("y").bg == some(fixed(rgb(0, 0, 0)))

  test "what cannot be used is refused, with its line":
    check problem("a\na fg=red") == "line 2: a is given twice"
    check problem("a+c fg=red\nc+a bg=red") == "line 2: c+a is given twice"
    check problem("fg=red\nbg=red") == "line 2: the line with no name is given twice"
    check problem("a fg=red fg=blue") == "line 1: fg is given twice"
    check problem("a size=2").startsWith("line 1: 'size' is not an attribute")
    check problem("a fg=#12345").contains("is not a colour")
    check problem("a fg=orange").contains("'orange' is not a colour")
    check problem("a weight=heavy").contains("this is bold, normal or dim")
    check problem("a underline=true").contains("this is yes or no")
    check problem("a fg").startsWith("line 1: 'fg' is not key=value")
    check problem("Bad fg=red").startsWith("line 1: 'Bad' is not a name of a style")
    check problem("v fg=red").startsWith("line 1: 'v' is not a name of a style")
    check problem("a+a fg=red").contains("a is named twice")
    check problem("$+$ fg=#000000").contains("$ is named twice")

suite "ui theme: comments":
  test "a line starting with #, and the end of a line from a # between spaces, are comments; a colour is not":
    let t = parseTheme(
      "# a comment\nRED=#ff0000 # red\nk fg=RED  #\nm fg=mix(#000000, #ffffff, 1) # white\n#n fg=#123456\nEXIT_ON_ERROR # while writing"
    )
    check t.fgOf("k") == rgb(255, 0, 0)
    check t.fgOf("m") == rgb(255, 255, 255)
    check not t.rules.anyIt(it.names == @["n"])
    check exitsOnError("EXIT_ON_ERROR # while writing")
    check problem("k fg=#ff0000#red").contains("not part of it")
      # (no space before: not a comment)

suite "ui theme: looks":
  test "a style over a look replaces what it gives and keeps the rest":
    let t = parseTheme("bold weight=bold\nred fg=red\nplain-weight weight=normal")
    let l = terminalLook.over(t.given("bold")).over(t.given("red"))
    check l.weight == wtBold
    check l.fg == Colour(kind: ckBasic, index: 1)
    check l.over(t.given("plain-weight")).weight == wtNormal

  test "the base look is the terminal's own, with what the base gives":
    check lookOf(parseTheme(""), @[]) == terminalLook
    check lookOf(parseTheme("bg=black"), @[]).bg == Colour(kind: ckBasic, index: 0)
    check lookOf(parseTheme("bg=black"), @[]).fg == Colour(kind: ckTerminal)

  test "the terminal codes of a look":
    check terminalCodes(terminalLook) == ""
    let t = parseTheme(
      "a fg=red\nk fg=bright-red bg=blue\nc fg=#010203 bg=#040506\nd weight=dim italic=yes underline=yes reverse=yes"
    )
    check terminalCodes(terminalLook.over(t.given("a"))) == "\e[31m"
    check terminalCodes(terminalLook.over(t.given("k"))) == "\e[91;44m"
    check terminalCodes(terminalLook.over(t.given("c"))) == "\e[38;2;1;2;3;48;2;4;5;6m"
    check terminalCodes(terminalLook.over(t.given("d"))) == "\e[2;3;4;7m"

suite "ui theme: nested rules and ties":
  let t = parseTheme(
    "fg=#808080\nselect fg=#0000ff\ncode fg=#ff0000 weight=normal\nem weight=bold\nselect+em fg=#00ff00\ntag reverse=yes"
  )
  test "each property comes from the rule with the most names that gives it":
    check t.look("select", "em").fg == rgb(0, 255, 0)
    check t.look("em", "select").fg == rgb(0, 255, 0)
    check t.look("select", "em").weight == wtBold
    check t.look("select", "tag").fg == rgb(0, 0, 255) and
      t.look("select", "tag").reverse
    check t.look("select", "em", "tag").fg == rgb(0, 255, 0)
    check t.ties("select", "em").len == 0

  test "a style the theme lacks changes nothing":
    check t.look("nosuch") == lookOf(t, @[])

  test "a tie drops the outermost style (the inner wins), and is reported":
    check t.look("select", "code").fg == rgb(255, 0, 0)
    check t.look("code", "select").fg == rgb(0, 0, 255)
    check t.look("select", "code").weight == wtNormal # (not tied: only code gives it)
    check t.ties("select", "code") ==
      @[Tie(stack: "select+code", property: prFg, winner: some("code"))]
    check $t.ties("select", "code")[0] == "select+code: fg from code (a tie)"

  test "the ties met while drawing are kept once each":
    let log = TieLog()
    let p = Paint(theme: t, painting: pnColour, ties: log)
    discard p.shown(@[span("a", "select", "code"), span("b", "select", "code")])
    check log.found.len == 1
    discard p.shown(@[span("a", "select")])
    check log.found.len == 1

suite "ui theme: drawing a line":
  test "a line is drawn as its spans say, and nothing else: a box-drawing character in no style is like the text round it":
    let p = Paint(theme: parseTheme("hide fg=bright-black"), painting: pnColour)
    check render(plain("a │ b"), p) == "a │ b"
    check render(@[span("a "), span("│", lineStyle), span(" b")], p) ==
      "a \e[90m│\e[0m b"
  test "the lines of a table in alt are drawn by the rules for alt and the line style together":
    let p = Paint(
      theme: parseTheme("hide fg=bright-black\nalt+hide fg=red"), painting: pnColour
    )
    check render(@[Span(text: "│", styles: @[styleName"alt", styleName"hide"])], p) ==
      "\e[31m│\e[0m"
  test "a backtick in a text is a character like any other: only a code span is typed":
    let p = Paint(theme: parseTheme("code fg=blue"), painting: pnColour)
    check render(plain("see `nch climbs` now"), p) == "see `nch climbs` now"

  test "a line ends cleared to the edge in the base's background, if it has one, in colour only":
    let base = parseTheme("bg=#102030 fg=#ffffff\nem fg=#ff8000")
    let colour = Paint(theme: base, painting: pnColour)
    check colour.background == "\e[38;2;255;255;255;48;2;16;32;48m"
    check colour.toEdge == colour.background & "\e[K\e[0m"
    for painting in [pnPlain, pnMarkup]:
      check Paint(theme: base, painting: painting).toEdge == ""
    let own = Paint(theme: parseTheme("fg=#ffffff\nem bg=#ff8000"), painting: pnColour)
    check own.background == "" and own.toEdge == ""
      # (the terminal's own background: nothing to clear, output as it was)

suite "ui theme: drawing as markup":
  test "as markup a line is its markup, with no colour, so that each style is seen by name":
    let p = Paint(theme: parseTheme("em weight=bold\ncode fg=blue"), painting: pnMarkup)
    check render(~"<em a> `b` c", p) == "<em a> <code b> c"
    check render(~"<select x>", p) == "<select x>" # (no `*`: the selection is named)

  test "as markup a line is what is drawn in colour, named: literal text in a message in its backticks":
    let p = Paint(theme: parseTheme("warn fg=red"), painting: pnMarkup)
    check render(~"<warn see `nch`>", p) == "<warn see \\`nch\\`>"
      # (a message is one colour: its literal text is not `code`, but between backticks, escaped in markup)

suite "ui theme: references and components":
  test "a reference is the colour of text in those styles, from the rules above":
    let t = parseTheme(
      "fg=#808080\na bg=#102030\nk fg=a.bg bg=a.fg\nc fg=red\nd bg=c.fg\ne fg=.fg\nf weight=bold\nj weight=f.weight italic=c.underline"
    )
    check t.fgOf("k") == rgb(0x10, 0x20, 0x30)
    check t.given("k").bg.get.colour == rgb(0x80, 0x80, 0x80) # (a's from the base)
    check t.given("d").bg.get.colour == Colour(kind: ckBasic, index: 1)
    check t.fgOf("e") == rgb(0x80, 0x80, 0x80)
    check t.given("j").weight == some(wtBold) and t.given("j").italic == some(false)

  test "a compound is referred to in brackets, and must need no tie broken":
    let t = parseTheme("a fg=#ff0000\nk weight=bold\nx fg=(a+k).fg weight=(k+a).weight")
    check t.fgOf("x") == rgb(255, 0, 0) and t.given("x").weight == some(wtBold)
    check problem("a fg=#ff0000\nk fg=#00ff00\nx fg=(a+k).fg").contains(
      "needs a tie broken"
    )
    check problem("a fg=#ff0000\nk fg=#00ff00\na+k fg=#0000ff\nx fg=(a+k).fg") ==
      "no error"

  test "components, assigned left to right: h wraps, the others are clipped":
    let t = parseTheme(
      "a fg=#808080\nk fg=a.fg{v=v^2}\nc fg=#ff0000{h=h+1/3}\nd fg=#ff0000{h=h-1/3}\ne fg=#808080{v=v+0.9}\nf fg=#102030{r=b,g=0,b=r}\nj fg=#ffffff{v = v * 2 - 1.5}"
    )
    check t.fgOf("k") == rgb(0x40, 0x40, 0x40)
    check t.fgOf("c") == rgb(0, 255, 0)
    check t.fgOf("d") == rgb(0, 0, 255)
    check t.fgOf("e") == rgb(255, 255, 255)
    check t.fgOf("f") == rgb(0x30, 0, 0x30)
    check t.fgOf("j") == rgb(0x80, 0x80, 0x80)

  test "a component minus a number with a fraction, written close: `h-0.25` is h minus 0.25, not a name and a property":
    let t = parseTheme(
      "a fg=#808080{v=v-0.25}\nk fg=#ff0000{h=h-0.5,s=s*0.5}\nhue-0 fg=#00ff00\nc fg=hue-0.fg"
    )
    check t.fgOf("a") == rgb(0x40, 0x40, 0x40)
    check t.fgOf("k") == rgb(0x80, 0xff, 0xff)
    check t.fgOf("c") == rgb(0, 255, 0)
      # (a name with a property after it is a reference)

  test "a component of another colour, and brackets in a calculation":
    let t = parseTheme(
      "a fg=#ff0000\nk bg=#808080\nc fg=#000000{r=k.bg.v,g=(a.fg.r+0)/2}\nd fg=#000000{r=(a+k).fg.r}"
    )
    check t.fgOf("c") == rgb(0x80, 0x80, 0)
    check t.fgOf("d") == rgb(255, 0, 0)

  test "what cannot be worked out is refused":
    check problem("k fg=a.fg\na fg=#808080").contains("no style a above this line")
    check problem("a fg=red\nk fg=a.fg{v=v^2}").contains(
      "only a #rrggbb colour has components"
    )
    check problem("a fg=#808080\nk fg=a").contains("a is a style: its colour is a.fg")
    check problem("a fg=#808080\nk fg=a.size").contains("'size' is not a property")
    check problem("a fg=#808080\nk fg=a.weight").contains("weight is not a colour")
    check problem("a fg=#808080{q=1}").contains("'q' is not a component")
    check problem("a fg=#808080{v=x}").contains("'x' is not a component")
    check problem("a fg=#808080{v=1/0}").contains("is not a number")
    check problem("a fg=#808080{v=0^-1}").contains("is not a number")
    check problem("a fg=#808080{v=(0-1)^0.5}").contains("is not a number")
    check problem("a fg=#808080{v=10^1000}").contains("too large")
    check problem(
      "a fg=#808080{v=1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000*1000000}"
    )
      .contains("too large")
    check problem("a fg=#808080{v=v").contains("expected")

suite "ui theme: variables":
  test "a variable is a number, used wherever a number is, worked out from the lines above":
    let t = parseTheme(
      "HALF=0.5\na fg=#ff0000\nA_2 = HALF * a.fg.r / 2\nk fg=#ffffff{v=HALF}\nm fg=#ffffff{v=A_2+HALF-0.5}\nn fg=#ffffff{v=v-A_2}"
    )
    check t.fgOf("k") == rgb(0x80, 0x80, 0x80)
    check t.fgOf("m") == rgb(0x40, 0x40, 0x40)
    check t.fgOf("n") == rgb(0xbf, 0xbf, 0xbf)
  test "what is not a variable, or not yet one, is refused":
    check problem("a fg=#808080{v=K}").contains("no variable K above this line")
    check problem("a fg=#808080{v=K}\nK=1").contains("no variable K above this line")
    check problem("K=1\nK=2").contains("the variable K is given twice")
    check problem("K-2=1").contains("is not the name of a variable")
    check problem("Kx=1").contains("is not the name of a variable")
    check problem("K=").contains("is not NAME=VALUE")
    check problem("K=v").contains("there is no colour here")
    check problem("K=1 2").contains("is not part of it")
    check problem("K=1\na fg=#808080{v=K-1}") == "no error"
      # (a hyphen after a name is a minus)

suite "ui theme: colour variables":
  test "a variable may be a colour, used where a colour is, its components read by name":
    let t = parseTheme(
      "RED=#ff0000\nBLUE=[2/3,1,1]\nk bg=#00ff00\nGREEN=k.bg\nDIM=RED{v=v/2}\nMID=mix(RED,BLUE,0.5)\nPAL=red\nH=RED.h+1/3\nm fg=RED\nn fg=DIM\no fg=MID\np fg=GREEN{v=0.5}\nq fg=PAL\nw fg=[H,1,1]\nx fg=(k).bg\nY=(k).bg.g\nz fg=#000000{g=Y}"
    )
    check t.fgOf("m") == rgb(255, 0, 0)
    check t.fgOf("n") == rgb(0x80, 0, 0)
    check t.fgOf("o") == rgb(255, 0, 255)
    check t.fgOf("p") == rgb(0, 0x80, 0)
    check t.fgOf("q") == Colour(kind: ckBasic, index: 1)
    check t.fgOf("w") == rgb(0, 255, 0)
    check t.fgOf("z") == rgb(0, 255, 0)
  test "a colour where a number is, or a number where a colour is, is refused":
    check problem("RED=#ff0000\nk fg=#000000{v=RED}").contains(
      "RED is a colour, not a number"
    )
    check problem("HALF=0.5\nk fg=HALF").contains("HALF is a number, not a colour")
    check problem("HALF=0.5\nk fg=mix(HALF,#000000,0.5)").contains("not a colour")
    check problem("RED=#ff00").contains("is not a colour")
    check problem("PAL=red\nk fg=#000000{v=PAL.v}").contains("only a #rrggbb colour")

suite "ui theme: colours in hsv":
  test "[h,s,v] is a colour, each a calculation: h wraps, the others are clipped":
    let t = parseTheme(
      "HUE=1/3\nk fg=[0,1,1]\nm fg=[HUE, 1, 1]\nn fg=[1+2/3,2,0.5*2]\no fg=[0,0,0.5]{v=v*2}\np fg=[k.fg.h+0.5,1,1]"
    )
    check t.fgOf("k") == rgb(255, 0, 0)
    check t.fgOf("m") == rgb(0, 255, 0)
    check t.fgOf("n") == rgb(0, 0, 255)
    check t.fgOf("o") == rgb(255, 255, 255)
    check t.fgOf("p") == rgb(0, 255, 255)
  test "what is not three calculations is refused":
    check problem("k fg=[0,1]").contains("expected")
    check problem("k fg=[0,1,1,1]").contains("expected")
    check problem("k fg=[0,1,v]").contains("there is no colour here")
    check problem("k fg=[0,1,1").contains("expected")

suite "ui theme: mixing colours":
  test "mix(A, B, K) is K of the way from A to B in hsv, as a scale is between two colours":
    let t = parseTheme(
      "K=0.5\na fg=#ff0000\nk fg=mix(a.fg, #0000ff, K)\nm fg=mix(#ff0000,[2/3,1,1],K){v=v/2}\nn fg=mix( #000000 , #ffffff , 2)\nx+$ fg=scale(#ff0000, #0000ff)"
    )
    check t.fgOf("k") == rgb(255, 0, 255)
    check t.fgOf("m") == rgb(0x80, 0, 0x80)
    check t.fgOf("n") == rgb(255, 255, 255) # (K clipped to 1)
    check t.look("x", "0.50").fg == t.fgOf("k") # (the same as the scale)
  test "what cannot be mixed is refused":
    check problem("k fg=mix(red,#000000,0.5)").contains("two #rrggbb colours")
    check problem("k fg=mix(#000000,#ffffff)").contains("expected")
    check problem("k fg=mix(#000000,#ffffff,0.5)x").contains("not part of it")
    check problem("mix fg=#ff0000\nk fg=mix.fg") == "no error"
      # (a style may be called mix)

suite "ui theme: scales":
  let t = parseTheme(
    "fg=#a0a0a0\n" & "$ bg=scale(#000000, #ffffff)\n" &
      "form+$ bg=scale(#ff0000, #0000ff) weight=bold\n" &
      "three+$ bg=scale(#000000, #ff0000, #ffffff)\n"
  )
  test "a number is drawn from the most specific scale, with what else its rule gives":
    let grey = t.look("fitness", "0.50")
    check grey.bg == rgb(128, 128, 128) and grey.fg == rgb(160, 160, 160)
    check t.look("0.00").bg == rgb(0, 0, 0)
    let form = t.look("form", "1.00")
    check form.bg == rgb(0, 0, 255) and form.weight == wtBold
    check t.look("alt", "form", "0.00").bg == rgb(255, 0, 0)
    check t.look("form").weight == wtNormal # (no number: not the rule's)

  test "the colours are spaced evenly, and a number is drawn between the two either side":
    check t.look("three", "0.50").bg == rgb(255, 0, 0)
    check t.look("three", "1.00").bg == rgb(255, 255, 255)
    check t.look("three", "0.25").bg.r in 115'u8 .. 130'u8
    let pink = t.look("three", "0.75").bg
    check pink.r == 255 and pink.g == pink.b and pink.g in 115'u8 .. 140'u8

  test "$ is a name like any other: a rule with it may give anything, and takes the background from a scale for all":
    let t = parseTheme(
      "bg=#101010\n" & "$ bg=scale(#000000, #ffffff)\n" & "x+$ fg=#ff0000 bg=.bg\n" &
        "$+y underline=yes"
    )
    check t.look("x", "0.50").bg == rgb(16, 16, 16) and
      t.look("x", "0.50").fg == rgb(255, 0, 0)
    check t.look("y", "0.50").underline and not t.look("y").underline
    check t.given("y+$").underline == some(true)

  test "a scale may be a variable, and be changed, each of its colours":
    let t = parseTheme(
      "a fg=#00ff00\nHEAT=scale(#ff0000, #0000ff)\nDIM=HEAT{v=v*0.5}\na+$ fg=HEAT\nm+$ fg=DIM\nc+$ fg=HEAT{v=v*0.5}{v=v*0.5}\nd+$ fg=scale(a.fg, #000000){v=1}"
    )
    check t.look("a", "0.00").fg == rgb(255, 0, 0)
    check t.look("m", "0.00").fg == rgb(0x80, 0, 0)
    check t.look("m", "1.00").fg == rgb(0, 0, 0x80)
    check t.look("c", "1.00").fg == rgb(0, 0, 0x40)
    check t.look("d", "0.00").fg == rgb(0, 255, 0)
    check t.look("d", "1.00").fg == rgb(255, 255, 255)

  test "whether a shade can be drawn, and names that are numbers":
    check t.hasScale("fitness") and t.hasScale("form")
    check not parseTheme("form+$ bg=scale(#000000, #ffffff)").hasScale("fitness")
    check not parseTheme("form+$ bg=#000000").hasScale("form") # (one colour)
    check numberOf("0.5") == some(0.5) and numberOf("1") == some(1.0)
    check numberOf("1.5").isNone and numberOf(".5").isNone and numberOf("a").isNone
    check isStyleName("0.37") and isStyleName("fitness") and not isStyleName("a.b")

  test "a scale has two colours #rrggbb or more, and a selector with $":
    check problem("a+$ bg=scale(#000000)").contains("two colours or more")
    check problem("a+$ bg=scale(red, blue)").contains("#rrggbb")
    check problem("a+$ bg=scale(#000000, #ffffff").contains("expected")
    check problem("a+$ bg=scale(#000000, #ffffff)x").contains("not part of it")
    check problem("# a theme\na bg=scale(#000000, #ffffff)") ==
      "line 2: a scale is for text with a number: its selector has $ (a+$)"
    check problem("bg=scale(#000000, #ffffff)").contains("($)")
    check problem("a+$ bg=#000000\n$+a bg=#000000").contains("given twice")
    check problem("scale fg=#ff0000\nk fg=scale.fg") == "no error"
      # (a style may be called scale)

  test "a scale is not a colour nor a number":
    let heat = "HEAT=scale(#ff0000, #0000ff)\n"
    check problem(heat & "k+$ fg=mix(HEAT, #000000, 0.5)").contains(
      "HEAT is a scale, not a colour"
    )
    check problem(heat & "k fg=#000000{v=HEAT}").contains(
      "HEAT is a scale, not a number"
    )
    check problem("ONE=1\nk fg=ONE").contains("ONE is a number, not a colour")

  test "a number in a selector, or read from a scale, is refused, saying what is written instead":
    check problem("a+0.5 bg=#000000").contains("$ is any (NAME+$ bg=scale(A, B, ...))")
    check problem("$ bg=scale(#000000, #ffffff)\nk fg=(0.5).bg") != "no error"

  test "a colour may be a change alone: of the colour found without its rule, as the text is drawn":
    let t = parseTheme(
      "fg=#808080\n" & "em fg=#ff0000\n" & "unit fg={v=v*0.5}\n" &
        "$ bg=scale(#000000, #808080, #ffffff)\n" & "zone bg={v=v*0.5}\n"
    )
    check t.look("unit").fg == rgb(0x40, 0x40, 0x40) # (the base's, dimmed)
    check t.look("em", "unit").fg == rgb(0x80, 0, 0) # (em's, dimmed)
    check t.look("unit", "em").fg == rgb(0x80, 0, 0)
      # (a tie: em wins it, and the change is of em's)
    check t.look("zone", "1.00").bg == rgb(0x80, 0x80, 0x80) # (the scale's, darker)
    check t.look("zone", "0.75").bg == rgb(0x60, 0x60, 0x60)
    check t.look("em").fg == rgb(255, 0, 0) # (only where the rule is)
  test "two changes of one colour: the least specific first; of two alike the outer, which loses the tie":
    let t = parseTheme(
      "fg=#808080\n" & "x fg={v=0.5}\n" & "y fg={v=v*2}\n" & "x+y+z fg={v=v/4}\n" &
        "x+w fg=#ff0000\n"
    )
    check t.look("x", "y").fg == rgb(255, 255, 255) # (x, then y: 0.5 doubled)
    check t.look("y", "x").fg == rgb(0x80, 0x80, 0x80) # (y, then x: set to 0.5)
    check t.ties("x", "y").len == 0 # (an order, not a tie)
    check t.look("x", "y", "z").fg == rgb(0x40, 0x40, 0x40)
      # (x+y+z last: a quarter of 1)
    check t.look("x", "w").fg == rgb(255, 0, 0)
      # (x+w is more specific than the change of x)
  test "a change applies where there is a colour with components; one that fails for a colour leaves it":
    let t = parseTheme("k fg={v=v*0.5}\nz fg=#000000\ninv fg={v=1/v}")
    check t.look("k").fg == Colour(kind: ckTerminal) # (the terminal's: no components)
    check t.look("z", "inv").fg == rgb(0, 0, 0)
  test "a change is refused where it cannot be read":
    check problem("k bg={q=1}").contains("'q' is not a component")
    check problem("k bg={v=v} x").contains("is not key=value")
    check problem("k bg={v=v}#000000").contains("is not part of it")
    check problem("K={v=v}").len > 0
      # (a variable is a colour, a scale or a number, never a change)

  test "the built-in themes have the scale for every shade":
    for (name, text) in builtInThemes:
      let th = parseTheme(text)
      check th.hasScale("any")
