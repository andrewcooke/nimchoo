import std/[sequtils, strutils, unittest]
import nimchoo/core/[errors, line, logfile, markup, tabular, theme]
import nimchoo/pkg/library/ui/[style, vocabulary]
import ../support/sources

proc problem(text: string): string =
  try:
    discard parseMarkup(text)
    "no error"
  except MarkupError as e:
    e.msg

func piece(text: string, styles: varargs[string]): Span =
  var names: seq[StyleName]
  for s in styles:
    names.add anyStyle(s)
  Span(text: text, styles: names)

suite "ui markup: reading":
  test "text with no markup is one piece in no style":
    check parseMarkup("plain text") == @[@[piece("plain text")]]
    check parseMarkup("") == @[newSeq[Span]()]

  test "a style covers its text, and the space after its name is not text":
    check parseMarkup("<good imported> 3 files") ==
      @[@[piece("imported", "good"), piece(" 3 files")]]
    check parseMarkup("<good  two>") == @[@[piece(" two", "good")]]

  test "styles nest, the outermost first":
    check parseMarkup("<em a <hide b> c>") ==
      @[@[piece("a ", "em"), piece("b", "em", "hide"), piece(" c", "em")]]

  test "a style runs over a newline, and each line has its own pieces":
    check parseMarkup("<hide one\ntwo> three") ==
      @[@[piece("one", "hide")], @[piece("two", "hide"), piece(" three")]]

  test "brackets and backslashes are escaped with a backslash":
    check parseMarkup("\\<x\\> a\\\\b") == @[@[piece("<x> a\\b")]]
    check parseMarkup("<em \\>>") == @[@[piece(">", "em")]]

  test "in th and tr a bar ends a cell (an empty span), \\| is a bar; elsewhere a bar is a bar":
    check parseMarkup("<tr a | <em b>>") ==
      @[
        @[
          piece("a ", "tr"),
          piece("", "tr", "|"),
          piece(" ", "tr"),
          piece("b", "tr", "em"),
        ]
      ]
    check parseMarkup("<th a \\| b>") == @[@[piece("a | b", "th")]]
    check parseMarkup("a | b") == @[@[piece("a | b")]]
    check parseMarkup("<tr `a|b`>") ==
      @[@[piece("a|b", "tr", "code")]] # (literal text is literal)
    check (~"<select <tr x | {1}>>") ==
      @[
        piece("x ", "select", "tr"),
        piece("", "select", "tr", "|"),
        piece(" 1", "select", "tr"),
      ]

  test "a style with nothing in it is an empty span in it: a blank line that keeps its style":
    check parseMarkup("<em >") == @[@[piece("", "em")]]
    check parseMarkup("<em <hide >>") == @[@[piece("", "em", "hide")]]
    check (~"<tr >") == @[piece("", "tr")]
    check parseMarkup("<em a>") == @[@[piece("a", "em")]]

  test "markup that cannot be read is refused, with where":
    check problem("a > b") == "at 3: this > closes no style (write \\> for a >)"
    check problem("a <em b") == "at 3: <em is not closed"
    check problem("< x>").startsWith("at 1: a < starts a style")
    check problem("<Em x>").startsWith("at 1: a < starts a style")
    check problem("<em!x>") ==
      "at 4: the name of a style is followed by a space: <em text>"
    check problem("a \\n").startsWith("at 3: a backslash goes only before")

  test "a style with nothing in it may be written without its space; fill with nothing in it is a space":
    check parseMarkup("a<em>b") == parseMarkup("a<em >b")
    check parseMarkup("a<fill>b")[0] == @[span("a"), filling(" "), span("b")]
    check (~"<em t><fill><hide 1/2>").text == "t 1/2"

suite "ui markup: drawing":
  let t = parseTheme("fg=white\nem weight=bold\nred fg=red\nline underline=yes")

  func looks(t: Theme, text: string): seq[Look] =
    for sp in parseMarkup(text)[0]:
      result.add lookOf(t, sp.styles)

  test "every span has the base look with its styles over it, in order":
    let p = looks(t, "a <red b <em c>> <line <red d>>")
    check p[0] == lookOf(t, @[])
    check p[1].fg == Colour(kind: ckBasic, index: 1)
    check p[2].fg == Colour(kind: ckBasic, index: 1)
    check p[2].weight == wtBold
    check p[4].underline
    check p[4].fg == Colour(kind: ckBasic, index: 1)

  test "a number is a style, one at a time":
    check parseMarkup("<fitness <0.37 x>>")[0][0].styles.mapIt($it) ==
      @["fitness", "0.37"]
    expect MarkupError:
      discard parseMarkup("<0.3 <0.7 x>>")

  test "a style the theme does not have changes nothing":
    check looks(t, "<red a <blue b>>")[1] == looks(t, "<red a>")[0]

  test "each span starts its look and ends with a reset; without colour, only the text":
    let red = parseTheme("red fg=red")
    let lines = parseMarkup("a <red b>\n<red c> d")
    check lines.mapIt(render(it, Paint(theme: red, drawing: dwColour))) ==
      @["a \e[31mb\e[0m", "\e[31mc\e[0m d"]
    check lines.mapIt(render(it, Paint(theme: red, drawing: dwPlain))) == @[
      "a b", "c d"
    ]

suite "ui markup: a line written back":
  test "a line written as markup reads back as the line, whatever is in it":
    for text in [
      "plain", "a <em b> c", "<em a <code b> c>", "x `y z` w", "<warn see `nch`>",
      "\\< \\> \\\\ \\` | in text", "<th a | b>", "<tr <em a> | \\| b>",
      "<select <tr a | b>>", "<same <tr a | b>>", "<em title><fill><hide 1/15>",
      "<em >", "<fitness <0.37 x>>", "<hrzone <0.60   >>", "",
    ]:
      for l in parseMarkup(text):
        check parseMarkup(markupOf(l)) == @[l]
  test "every style is named, literal text too; a backslash only where markup would read the character":
    check markupOf(~"x `y` <em z>") == "x <code y> <em z>"
    check markupOf(~"a | b \\< c") == "a | b \\< c"
    check markupOf(~"<tr a \\| b | c>") == "<tr a \\| b | c>"
    check markupOf(~"<em title><fill><hide 1/15>") == "<em title><fill><hide 1/15>"
  test "a table's line made in the code is written as it would be typed":
    check markupOf(rowLine(@[plain("a"), ~"<em b>"], @[styleName"select"])) ==
      "<select <tr a | <em b>>>"
    check markupOf(headingsLine(@["x", ""])) == "<th x | >"
    check markupOf(rowLine(@[plain("")])) == "<tr>"

suite "ui markup: ~, read when compiled":
  test "the markup is read, and the values are put in as fmt puts them":
    let n = 3
    let l = ~"<good imported> {n} files <hide ({1.25:.2f}s)>"
    check l.text == "imported 3 files (1.25s)"
    check l.mapIt($it.styles) == @["@[good]", "@[]", "@[hide]"]

  test "a value is plain text, whatever it holds":
    let name = "<bad> x \\<y `z"
    let l = ~"<em {name}>"
    check l.len == 1 and l[0].text == name and l[0].styles == @[anyStyle("em")]
    check not l[0].isCode

  test "backticks are literal text: exactly <code ...>, with backticks again in the plain text":
    let a = ~"use `nch climbs --retired` to see it"
    let b = ~"use <code nch climbs --retired> to see it"
    check a == b
    check a[1].isCode and a[1].text == "nch climbs --retired"
    check a.text == "use nch climbs --retired to see it"
    check a.plainText == "use `nch climbs --retired` to see it"
    check (~"a \\` b").text == "a ` b" # (a backslash before it: a backtick)

  test "in colour, literal text is in its style without backticks; in a warning, one colour with them":
    let t = parseTheme("code fg=blue\nwarn fg=yellow")
    let colour = Paint(theme: t, drawing: dwColour)
    check render(~"x `y`", colour) == "x \e[34my\e[0m"
    check render(~"<warn x `y`>", colour) == "\e[33mx `y`\e[0m"
    check render(~"<warn x `y`>", Paint(theme: t, drawing: dwPlain)) == "x `y`"

  test "braces are doubled, as in fmt; a line with nothing is empty":
    check (~"{{x}}").text == "{x}"
    check (~"").len == 0

  test "a style can be a value: a log event (its style from the vocabulary) or a StyleName":
    let n = 3
    let l = ~"<{leImported} imported {n}>, <{leFailed} failed 0>"
    check l.text == "imported 3, failed 0"
    check l[0].styles == @[style(leImported)] and l[2].styles == @[style(leFailed)]
    let chosen = styleName"select"
    check (~"<{chosen} x <em y>>")[1].styles == @[chosen, styleName"em"]
    check not compiles(~"<{42} x>") # (an int has no style)

  test "markup that cannot be read, or a style the built-in theme lacks, does not compile":
    check compiles(~"<good x>")
    check not compiles(~"<goood x>")
    check not compiles(~"<good x")
    check not compiles(~"x {y")
    check not compiles(~"x }")
    check not compiles(~"x `y")
    check not compiles(~"<em x `y> z`")

suite "ui markup: lines are written as markup":
  test "no sentence is made with fmt and then made a line (its values would be plain text: write it with ~)":
    func madeFromText(text: string): seq[int] =
      ## The lines (from 1) where `plain` or `span` is given `fmt` or `&"...`, however the call is broken over lines.
      let code =
        text.splitLines.mapIt(if it.strip.startsWith("#"): "" else: it).join("\n")
      for name in ["plain", "span"]:
        var at = code.find(name)
        while at >= 0:
          var k = at + name.len
          if at == 0 or code[at - 1] notin IdentChars:
            while k < code.len and code[k] in Whitespace + {'('}:
              inc k
            if code.continuesWith("fmt", k) or code.continuesWith("&\"", k):
              result.add code[0 ..< at].count('\n') + 1
          at = code.find(name, at + name.len)

    var found: seq[string]
    for s in sources("src"):
      for n in madeFromText(s.text):
        found.add s.path & ":" & $n
    check madeFromText("x = plain(\n  fmt\"{a}\")\n# plain(fmt\"\")\nexplain(fmt\"\")") ==
      @[1]
    check found.len == 0
    if found.len > 0:
      echo found.join("\n")
  test "names that are typed, listed: each in code, plain text between":
    let l = codeList(["map", "plot"])
    check l.text == "map, plot"
    check l.mapIt(it.styles.mapIt($it)) == @[@["code"], @[], @["code"]]
    check codeList(newSeq[string]()).len == 0
